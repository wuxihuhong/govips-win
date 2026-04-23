# 本次任务涉及的工具清单

这份清单不只列最终留下来并且有效的工具，也把中途试过、最后没有采用的方案一起记下来。这样以后回头看时，你能知道哪些是当前正式依赖，哪些只是排查过程留下的痕迹。

## 最终采用并且当前有效的工具

| 名称 | 作用 | 位置 | 当前状态 | 对系统或项目的影响 |
| --- | --- | --- | --- | --- |
| pkgconfiglite 0.28.0 | 提供 `pkg-config.exe`，给 `govips` 编译期读取 `.pc` 文件 | `C:\ProgramData\chocolatey\bin\pkg-config.exe` | 已安装，当前构建依赖它 | 给系统新增了一个全局可执行文件。它会进入命令搜索路径，其他项目如果也调用 `pkg-config`，也可能命中它。 |
| libvips 8.18.2 Windows 开发包 | 提供 `libvips` 的 DLL、头文件、导入库和 `.pc` 文件 | `d:\devs\govips\.tools\vips` | 已解压，当前构建和运行都依赖它 | 主要影响是占用仓库磁盘空间，并让这个仓库具备本地自带依赖的能力。因为放在项目 `.tools` 下，不会直接污染系统 PATH。 |
| libvips 压缩包 | 作为本地缓存，便于重复解压或重新初始化 | `d:\devs\govips\.tools\vips.zip` | 已保留 | 只占磁盘空间，不直接参与运行。 |
| llvm-mingw 20260421 UCRT | 当前正式使用的 Windows C/C++ 工具链，供 `cgo` 链接 `govips` | `d:\devs\govips\.tools\llvm-mingw\llvm-mingw-20260421-ucrt-x86_64` | 已解压，当前构建依赖它 | 主要影响是占用仓库磁盘空间。因为通过项目任务临时加入 PATH，不会直接改系统默认编译器。 |
| llvm-mingw 压缩包 | 作为本地缓存，便于重复解压或重新初始化 | `d:\devs\govips\.tools\llvm-mingw.zip` | 已保留 | 只占磁盘空间，不直接参与运行。 |
| MinGW 兼容 `.a` 导入库 | 给 `llvm-mingw` 链接器使用的库名入口 | `d:\devs\govips\.tools\vips\lib\libvips.a`、`d:\devs\govips\.tools\vips\lib\libglib-2.0.a`、`d:\devs\govips\.tools\vips\lib\libgobject-2.0.a`、`d:\devs\govips\.tools\vips\lib\libgio-2.0.a` | 已存在，当前构建依赖它们 | 它们不影响系统，只影响这个仓库的本地链接行为。作用是让 `mingw` 风格链接器能顺利找到导入库。 |

## 中途试过，但最终没有作为正式方案采用的工具或路径

| 名称 | 当时为什么会试它 | 位置 | 当前状态 | 对系统或项目的影响 |
| --- | --- | --- | --- | --- |
| `winget` 安装的 `MartinStorsjo.LLVM-MinGW.UCRT` | 尝试用系统包管理器直接装 `llvm-mingw`，省掉手工下载 | 未找到稳定安装目录；`winget list --id MartinStorsjo.LLVM-MinGW.UCRT` 当前查不到已安装项 | 这次尝试没有形成可复用的正式安装结果，因此最终没采用 | 可能在系统临时目录里留下过下载缓存，但当前没有发现可作为正式工具链使用的注册安装位置。对日常系统影响通常很小。 |
| 机器上原有的 TDM-GCC 10.3.0 | 最开始直接利用系统现有 GCC 做 `cgo` 构建测试 | `d:\TDM-GCC-64\bin\gcc.exe` | 当前仍然存在，但不是本项目最终使用的工具链 | 它不是这次任务安装的，但排查时参与过构建。最大的影响是如果 PATH 优先命中它，可能让你误以为“编译成功就代表环境没问题”，实际上它在这个项目里不是最稳的方案。 |

## 这次顺手修正过、会影响构建结果的文件

这些不是“工具”，但和最后为什么能编过密切相关。

| 文件 | 位置 | 当前状态 | 影响 |
| --- | --- | --- | --- |
| `vips.pc` | `d:\devs\govips\.tools\vips\lib\pkgconfig\vips.pc` | 当前 `Libs.private:` 为空 | 这是为了避免 Windows 下某些 `pkg-config` 行为把不需要的私有链接参数带进来，导致链接阶段变脏。 |
| VS Code build 任务配置 | `d:\devs\govips\.vscode\tasks.json` | 当前已固定使用工作区里的 `llvm-mingw`、`libvips` 和 `pkg-config` | 这让项目构建不再依赖系统默认编译器或系统 PATH 的偶然状态。 |
| VS Code 启动配置 | `d:\devs\govips\.vscode\launch.json` | 当前已补上 `libvips` 运行时 PATH | 这保证生成的 exe 启动时能找到 DLL。 |

## 一眼看懂当前局面

如果你只想记住最关键的结论，可以看这一段：

1. 当前正式可用的组合是：`pkgconfiglite + libvips 8.18.2 + llvm-mingw UCRT`。
2. 这些正式依赖里，只有 `pkgconfiglite` 是装到了系统层；其余主要都放在项目 `.tools` 目录。
3. `winget` 那次 `LLVM-MinGW.UCRT` 尝试没有沉淀成有效安装，所以不算当前依赖。
4. `TDM-GCC` 还在你的机器上，但它不是这次项目最终采用的编译链。

如果你以后想清理环境，最安全的顺序通常是：

1. 先确认项目不再需要原生 Windows 构建。
2. 再决定要不要删除 `.tools\vips`、`.tools\llvm-mingw` 以及对应 zip 缓存。
3. `pkgconfiglite` 如果没有别的项目依赖，也可以考虑卸载；但卸载前先确认没有其他项目在用 `pkg-config.exe`。

## 清理入口

如果你要清理这次排查过程留下的缓存或可选依赖，可以直接看：

1. [cleanup-govips-windows.ps1](cleanup-govips-windows.ps1)
2. [cleanup-govips-windows.md](cleanup-govips-windows.md)

脚本默认只输出报告，不会直接删除文件。真正执行删除时，需要显式传 `-Mode Clean -Force`。