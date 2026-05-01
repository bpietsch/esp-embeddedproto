#!/usr/bin/env python3
"""
generate.py — standalone helper to run protoc with the EmbeddedProto plugin.

Useful when you want to generate code outside of a CMake build (e.g. CI,
editor integration, manual regeneration).

Prerequisites:
    pip install -e <component_dir>/EmbeddedProto/generator/

Usage:
    python3 scripts/generate.py \\
        --proto-path proto/ \\
        --out-dir src/generated \\
        proto/my_message.proto proto/other.proto
"""

import argparse
import os
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
COMPONENT_DIR = SCRIPT_DIR.parent
GENERATOR_DIR = COMPONENT_DIR / "EmbeddedProto" / "generator"


def find_protoc() -> str:
    protoc = shutil.which("protoc")
    if not protoc:
        sys.exit(
            "ERROR: protoc not found in PATH.\n"
            "  macOS : brew install protobuf\n"
            "  Ubuntu: sudo apt install -y protobuf-compiler\n"
        )
    return protoc


def find_plugin() -> str:
    """Return the path to the protoc-gen-eams plugin executable."""
    # 1. Environment override
    override = os.environ.get("EMBEDDEDPROTO_PLUGIN")
    if override and Path(override).exists():
        return override

    # 2. Installed entry-point
    installed = shutil.which("protoc-gen-eams")
    if installed:
        return installed

    # 3. Synthesise a wrapper for the bundled package (not installed)
    pkg_dir = GENERATOR_DIR
    pb2 = pkg_dir / "EmbeddedProto" / "embedded_proto_options_pb2.py"
    if not pb2.exists():
        sys.exit(
            "ERROR: EmbeddedProto generator is not installed.\n"
            "Install it with:\n"
            f"  pip install -e {pkg_dir}\n"
            "Or run scripts/setup.sh."
        )

    # Create a temp wrapper (caller is responsible for cleanup via tempfile.TemporaryDirectory)
    # We return a tuple so the caller knows it needs a tmpdir context.
    return None  # sentinel: caller will handle


def make_wrapper(tmp_dir: str) -> str:
    """Create a shell wrapper that invokes the bundled Python generator."""
    python = sys.executable
    pkg_dir = GENERATOR_DIR
    wrapper = os.path.join(tmp_dir, "protoc-gen-eams")
    with open(wrapper, "w") as f:
        f.write(
            f"#!/bin/sh\n"
            f"exec \"{python}\" -c \"\n"
            f"import sys\n"
            f"sys.path.insert(0, '{pkg_dir}')\n"
            f"from EmbeddedProto.main import main_plugin\n"
            f"main_plugin()\n"
            f"\"\n"
        )
    os.chmod(wrapper, os.stat(wrapper).st_mode
             | stat.S_IEXEC | stat.S_IXGRP | stat.S_IXOTH)
    return wrapper


def run_protoc(
    protoc: str,
    plugin: str,
    out_dir: Path,
    proto_paths: list[str],
    proto_files: list[str],
    verbose: bool,
) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)

    path_flags: list[str] = []
    # Always include the generator dir so protoc can resolve embedded_proto_options.proto
    path_flags.append(f"-I{GENERATOR_DIR}")
    for p in proto_paths:
        path_flags.append(f"-I{p}")
    # Add the directory of each proto file
    for pf in proto_files:
        d = str(Path(pf).resolve().parent)
        flag = f"-I{d}"
        if flag not in path_flags:
            path_flags.append(flag)

    cmd = [
        protoc,
        f"--plugin=protoc-gen-eams={plugin}",
        f"--eams_out={out_dir}",
        *path_flags,
        *proto_files,
    ]

    if verbose:
        print("Running:", " ".join(cmd))

    result = subprocess.run(cmd, capture_output=not verbose)
    if result.returncode != 0:
        if not verbose:
            sys.stderr.buffer.write(result.stderr)
        sys.exit(f"ERROR: protoc exited with code {result.returncode}")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate EmbeddedProto C++ headers from .proto files.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "proto_files",
        nargs="+",
        metavar="PROTO_FILE",
        help=".proto file(s) to compile",
    )
    parser.add_argument(
        "--proto-path",
        action="append",
        default=[],
        metavar="DIR",
        dest="proto_paths",
        help="Additional protoc -I search path (repeatable)",
    )
    parser.add_argument(
        "--out-dir",
        default="generated",
        metavar="DIR",
        help="Output directory for generated .h files (default: generated/)",
    )
    parser.add_argument(
        "-v", "--verbose",
        action="store_true",
        help="Print the protoc command before running it",
    )
    args = parser.parse_args()

    protoc = find_protoc()

    with tempfile.TemporaryDirectory() as tmp:
        plugin = find_plugin()
        if plugin is None:
            plugin = make_wrapper(tmp)

        run_protoc(
            protoc=protoc,
            plugin=plugin,
            out_dir=Path(args.out_dir),
            proto_paths=args.proto_paths,
            proto_files=args.proto_files,
            verbose=args.verbose,
        )

    generated = sorted(Path(args.out_dir).glob("*.h"))
    print(f"Generated {len(generated)} file(s) in {args.out_dir}:")
    for f in generated:
        print(f"  {f}")


if __name__ == "__main__":
    main()
