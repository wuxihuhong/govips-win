# govips-win

This repository is a small, reproducible example of how to build [govips](https://github.com/davidbyttow/govips) natively on Windows.

The main purpose of the project is not the demo image resize itself. The real goal is to pin down a Windows build chain that works reliably with `govips`, `cgo`, and `libvips`.

## What This Repository Proves

This workspace demonstrates a Windows-native setup where:

1. Go can build `govips` with `cgo` enabled.
2. `pkg-config` can resolve the `libvips` package metadata.
3. The `libvips` Windows development package can be linked correctly.
4. The resulting executable can start successfully on Windows.

The verified toolchain in this repository is:

1. `pkgconfiglite`
2. `libvips` 8.18.2 Windows development package
3. `llvm-mingw` UCRT toolchain

## Repository Layout

- `main.go`: minimal entry point.
- `run_windows.go`: Windows-only example that loads `photo.jpg`, scales it to 50%, and writes `resized.jpg`.
- `setup-govips-windows.ps1`: bootstrap script that downloads and prepares the working toolchain.
- `govips-windows-setup.md`: manual explanation of the same setup, step by step.
- `tools.md`: notes about the tools that were kept, tested, or rejected during setup.
- `cleanup-govips-windows.ps1`: optional cleanup script for cached tools and artifacts.
- `.vscode/tasks.json`: project-local build task with all required environment variables.

## Quick Start

### 1. Prepare the Windows toolchain

Run the setup script from PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\setup-govips-windows.ps1
```

What it does:

1. Installs `pkgconfiglite` with Chocolatey if `pkg-config` is missing.
2. Downloads the `libvips` Windows development package into `.tools/vips`.
3. Downloads `llvm-mingw` into `.tools/llvm-mingw`.
4. Normalizes `vips.pc` for Windows linking.
5. Creates the `.a` import library aliases expected by the MinGW-style linker.
6. Validates `pkg-config`, `libvips`, and `go build`.

If you only want to prepare dependencies and skip the final build validation:

```powershell
powershell -ExecutionPolicy Bypass -File .\setup-govips-windows.ps1 -SkipBuildValidation
```

### 2. Build the example

You can build with the VS Code task already included in the workspace:

1. Run the task `build govips-win`.
2. The output executable will be written to `target/debug_bin/govips-win.exe`.

Or build manually in a shell after exporting equivalent environment variables.

## Run the Example

The sample expects `photo.jpg` in the repository root.

After building, run:

```powershell
.\target\debug_bin\govips-win.exe
```

If the runtime environment is correct, the program will create `resized.jpg` in the repository root.

## Why This Setup Uses llvm-mingw

This repository intentionally does not treat every Windows GCC toolchain as interchangeable.

The verified outcome here is that:

1. Some existing GCC-based Windows environments can compile the code.
2. That does not guarantee the produced executable will start reliably with this `libvips` binary set.
3. The `llvm-mingw` UCRT toolchain is the combination that was validated for both build and startup.

If your machine already has another GCC installed, do not assume it is safe to reuse for this project until you verify the full build-and-run chain.

## Manual Setup Reference

If you want to understand the Windows setup instead of just running the script, read:

- `govips-windows-setup.md`
- `tools.md`

The manual guide explains:

1. Why `govips` needs a full C toolchain on Windows.
2. How `pkg-config` and `.pc` files fit into the build.
3. Why the import libraries need MinGW-friendly `.a` names.
4. Why the project keeps the toolchain in `.tools` instead of depending on global PATH state.

## Cleanup

If you want to remove temporary archives, build outputs, or even the full local toolchain, use:

- `cleanup-govips-windows.ps1`
- `cleanup-govips-windows.md`

The cleanup script defaults to report mode. It only deletes files when you explicitly choose clean mode and pass `-Force`.

## Requirements

To use this repository as-is, you should have:

1. Windows
2. Go 1.26 or newer
3. PowerShell
4. Chocolatey available if `pkg-config` is not already installed

## Expected Result

You can consider the Windows setup healthy when all of the following are true:

1. `pkg-config --modversion vips` returns a version.
2. `.tools\vips\bin\vips.exe --version` runs.
3. The workspace build task or `go build` succeeds.
4. `target\debug_bin\govips-win.exe` starts successfully.

At that point, this repository has done its job: it proves that `govips` can be built and launched natively on Windows with a reproducible local toolchain.