# govips Windows 清理清单

这份清单是给 [cleanup-govips-windows.ps1](cleanup-govips-windows.ps1) 配套使用的。它的目标不是“一键把所有东西都删掉”，而是把不同层级的清理项拆开，让你知道哪些是安全缓存，哪些会直接影响原生 Windows 构建。

## 清理原则

先看报告，再决定要不要删除。

脚本默认只做清点，不做删除：

```powershell
powershell -ExecutionPolicy Bypass -File .\cleanup-govips-windows.ps1
```

如果你只是想先看有哪些东西能删，这是最合适的入口。

## 分类说明

### 1. 安全清理项

这些东西删掉以后，不会破坏最终选定的原生方案，只会失去缓存或产物。

对应开关：

1. `-IncludeWingetTemp`
2. `-IncludeWorkspaceArchives`
3. `-IncludeBuildOutput`
4. `-IncludeGoBuildCache`
5. `-AllSafe`

这里面具体包括：

1. `winget` 那次失败尝试留在 `%LOCALAPPDATA%\Temp\WinGet` 里的缓存。
2. 项目下 `.tools\vips.zip` 和 `.tools\llvm-mingw.zip` 这两个压缩包缓存。
3. `target\debug_bin\govips-win.exe` 这类可重新构建出来的产物。
4. Go 的共享构建缓存目录。

其中第 4 条虽然也能重建，但它是全局 Go 缓存，不只影响这个项目，所以脚本把它归到“可选安全项”，不是默认静默清掉。

### 2. 高风险可选项

这些东西一删，当前原生 Windows 构建链就会断。

对应开关：

1. `-IncludeWorkspaceTools`
2. `-IncludePkgConfigLite`
3. `-AllOptional`

这里面具体包括：

1. `.tools\vips`
2. `.tools\llvm-mingw`
3. 系统里的 `pkgconfiglite`

这几个清理动作不是“清缓存”，而是“拆环境”。只有在你确定之后不再需要这套原生 Windows 方案时才适合做。

## 常用执行方式

### 只看报告

```powershell
powershell -ExecutionPolicy Bypass -File .\cleanup-govips-windows.ps1
```

### 清理失败尝试留下的缓存和压缩包

```powershell
powershell -ExecutionPolicy Bypass -File .\cleanup-govips-windows.ps1 -Mode Clean -IncludeWingetTemp -IncludeWorkspaceArchives -Force
```

### 清理所有低风险项

```powershell
powershell -ExecutionPolicy Bypass -File .\cleanup-govips-windows.ps1 -Mode Clean -AllSafe -Force
```

### 连正式依赖也一起拆掉

```powershell
powershell -ExecutionPolicy Bypass -File .\cleanup-govips-windows.ps1 -Mode Clean -AllSafe -AllOptional -Force
```

这个命令很重。执行前你要明确知道：删完以后，这个项目的原生 Windows govips 环境就不再可用，需要重新跑 setup。

## 这次任务里最值得优先清理的无效残留

如果你的目标只是“把测试过程里留下的无效尝试清干净”，优先关注下面这类项目：

1. `%LOCALAPPDATA%\Temp\WinGet\MartinStorsjo.LLVM-MinGW.UCRT...`
2. `%LOCALAPPDATA%\Temp\WinGet\cache\...\MartinStorsjo\LLVM-MinGW`

它们来自那次没有真正形成可用安装的 `winget` 尝试，删掉不会影响现在项目里已经固定好的 `.tools\llvm-mingw`。

## 一个实用建议

如果你还会继续在这台机器上维护这个项目，比较稳的做法通常是：

1. 先删 `winget` 失败尝试残留。
2. 再决定要不要删 `.zip` 缓存。
3. 保留 `.tools\vips` 和 `.tools\llvm-mingw`。
4. 不动 `pkgconfiglite`，除非你明确知道没有别的项目会用它。