#!/usr/bin/env python3
"""Remove GLSL uniform initializers from OpenMW's shaders.

GLSL ES 1.00 (what gl4es targets) does not allow initializers on uniforms,
and gl4es' shader converter does not strip them. OpenMW 0.51 ships a handful
(e.g. `uniform bool x = false;`), which otherwise fail to compile on the
device. This script is idempotent and is run on the generated resources
directory as part of the build.
"""
import pathlib
import re
import sys

UNIFORM_INIT = re.compile(r"(?m)^(\s*uniform\s+[A-Za-z_][^;=]*?)\s*=\s*[^;]+;")

# The .h.glsl files contain only @link directives and prototypes. Inlining the
# corresponding .glsl file puts the actual definitions into the shader, which
# is required by the Mali GLSL compiler (and matches PortMaster's GLES patch).
LINK_INCLUDES = (
    ("lib/core/vertex.h.glsl", "lib/core/vertex.glsl"),
    ("lib/core/fragment.h.glsl", "lib/core/fragment.glsl"),
)


def main() -> int:
    if len(sys.argv) != 2:
        print(f"usage: {sys.argv[0]} <resources-dir>", file=sys.stderr)
        return 2
    shaders = pathlib.Path(sys.argv[1]) / "shaders"
    if not shaders.is_dir():
        print(f"no shaders directory at {shaders}", file=sys.stderr)
        return 1

    changed = 0
    for path in shaders.rglob("*"):
        if path.suffix not in (".vert", ".frag", ".glsl"):
            continue
        text = path.read_text(encoding="utf-8", errors="surrogateescape")
        fixed = UNIFORM_INIT.sub(r"\1;", text)
        rel = path.relative_to(shaders).as_posix()
        # Never rewrite includes inside lib/core itself: vertex.glsl includes
        # vertex.h.glsl, and replacing that would make it include itself.
        if not rel.startswith("lib/core/"):
            for old, new in LINK_INCLUDES:
                fixed = fixed.replace(f'"{old}"', f'"{new}"')
        else:
            # The definitions are now inlined by the .glsl includes above.
            # Do not also compile the helper files as separate shader objects:
            # they have no main(), which the Mali GLSL compiler rejects.
            if rel in ("lib/core/vertex.h.glsl", "lib/core/fragment.h.glsl"):
                fixed = "\n".join(
                    line for line in fixed.splitlines()
                    if not line.lstrip().startswith("@link ")
                ) + "\n"
        if fixed != text:
            path.write_text(fixed, encoding="utf-8", errors="surrogateescape")
            print(f"fixed GLES shader issue(s): {path.relative_to(shaders)}")
            changed += 1
    print(f"shader fix: {changed} file(s) changed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
