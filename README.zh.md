# govips-win

这个仓库是一个最小但可复现的示例，用来说明如何在 Windows 上原生构建 [govips](https://github.com/davidbyttow/govips)。

这个项目的重点不在于图片缩放示例本身，而在于把一条可以稳定工作的 Windows 构建链固定下来，让 `govips`、`cgo` 和 `libvips` 能在同一个环境里正确配合。

## 这个仓库实际证明了什么

这个工作区展示了一套 Windows 原生方案，在这套方案里：

1. Go 可以在开启 `cgo` 的前提下构建 `govips`。
2. `pkg-config` 可以正确解析 `libvips` 的包信息。
3. `libvips` 的 Windows 开发包可以被正确链接。
4. 最终生成的可执行文件可以在 Windows 上正常启动。

这个仓库里已经验证过的工具链组合是：

1. `pkgconfiglite`
2. `libvips` 8.18.2 Windows 开发包
3. `llvm-mingw` UCRT 工具链

## 仓库结构

- `main.go`：最小入口。
- `run_windows.go`：仅在 Windows 下编译的示例逻辑，读取 `photo.jpg`，缩放到 50%，输出 `resized.jpg`。
- `setup-govips-windows.ps1`：自动下载并准备可用工具链的初始化脚本。
- `govips-windows-setup.md`：对同一套安装过程的手工说明。
- `tools.md`：记录本次 setup 过程中保留、验证过或被排除的工具。
- `cleanup-govips-windows.ps1`：用于清理缓存工具和构建产物的可选脚本。
- `.vscode/tasks.json`：项目级构建任务，里面已经固定了所需环境变量。

## 快速开始

### 1. 准备 Windows 工具链

在 PowerShell 里运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\setup-govips-windows.ps1
```

这个脚本会完成下面几件事：

1. 如果系统里还没有 `pkg-config`，就通过 Chocolatey 安装 `pkgconfiglite`。
2. 把 `libvips` Windows 开发包装到 `.tools/vips`。
3. 把 `llvm-mingw` 下载到 `.tools/llvm-mingw`。
4. 为 Windows 链接场景修正 `vips.pc`。
5. 补出 MinGW 风格链接器需要的 `.a` 导入库别名。
6. 验证 `pkg-config`、`libvips` 和 `go build` 是否可用。

如果你只想准备依赖，不想执行最后的构建校验：

```powershell
powershell -ExecutionPolicy Bypass -File .\setup-govips-windows.ps1 -SkipBuildValidation
```

### 2. 构建示例程序

你可以直接使用工作区里已经准备好的 VS Code task：

1. 运行任务 `build govips-win`。
2. 输出文件会生成到 `target/debug_bin/govips-win.exe`。

如果你愿意，也可以在命令行里手工设置等价环境变量后执行构建。

## 运行示例

示例程序默认会在仓库根目录查找 `photo.jpg`。

构建完成后运行：

```powershell
.\target\debug_bin\govips-win.exe
```

如果运行时环境没有问题，程序会在仓库根目录输出 `resized.jpg`。

## 为什么这里固定使用 llvm-mingw

这个仓库明确不把所有 Windows GCC 工具链都视为等价替代品。

这里已经验证过的结论是：

1. 某些现成的 GCC 环境确实可以把代码编译通过。
2. 但这并不等于最终生成的 exe 能和这套 `libvips` 二进制稳定配合。
3. 这次经过完整验证、确认能同时通过构建和启动的组合，是 `llvm-mingw` UCRT。

如果你的机器上已经装了别的 GCC，不要默认认为它可以直接复用到这个项目，除非你已经验证过完整的构建和运行链路。

## 手工安装参考

如果你不想只跑脚本，而是想理解这套 Windows 环境到底是怎么接起来的，可以继续看：

- `govips-windows-setup.md`
- `tools.md`

手工说明里重点讲了下面这些问题：

1. 为什么 `govips` 在 Windows 上需要完整的 C 工具链。
2. `pkg-config` 和 `.pc` 文件在构建里分别负责什么。
3. 为什么要补 MinGW 可识别的 `.a` 导入库名字。
4. 为什么工具链放在 `.tools` 目录下，而不是依赖系统 PATH 的偶然状态。

## 清理

如果你想清理压缩包缓存、构建产物，甚至整套本地工具链，可以看：

- `cleanup-govips-windows.ps1`
- `cleanup-govips-windows.md`

清理脚本默认只输出报告。只有在你显式选择 clean 模式并传入 `-Force` 时，它才会真正删除内容。

## 依赖要求

如果你要直接使用这个仓库，至少需要：

1. Windows
2. Go 1.26 或更高版本
3. PowerShell
4. 如果系统里还没有 `pkg-config`，则需要可用的 Chocolatey

## 成功标准

如果下面 4 条都成立，就可以认为这套 Windows 环境已经打通：

1. `pkg-config --modversion vips` 能返回版本号。
2. `.tools\vips\bin\vips.exe --version` 能运行。
3. 工作区里的构建任务或 `go build` 能通过。
4. `target\debug_bin\govips-win.exe` 能正常启动。

做到这一步，这个仓库就完成了它的目标：它证明了 `govips` 可以通过一套可复现的本地工具链，在 Windows 上完成原生构建和启动。