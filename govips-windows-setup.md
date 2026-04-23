# govips Windows 手动安装说明

这份说明不是教你怎么运行脚本，而是把脚本背后的手工过程讲清楚。你可以把它理解成一句话：让 Go 在 Windows 上调用到 libvips，关键不是 `go get`，而是把它依赖的那套 C 世界一起接好。

## 先讲原理

`govips` 不是纯 Go 库，它底层通过 `cgo` 去调用 `libvips`。

这意味着 Windows 上要同时满足 4 件事：

1. Go 本身能开 `cgo`。
2. `pkg-config` 能告诉编译器头文件和库文件在哪里。
3. `libvips` 的头文件、DLL、导入库要齐全。
4. 你选的 C 编译器要和这套 Windows 二进制兼容。

前面编译失败时，表面报错是找不到 `pkg-config`，但真正的问题其实是整条链没补完整。后面又碰到一个更隐蔽的问题：有些 Windows GCC 组合虽然能把程序编出来，但编出来的 exe 运行时不稳定，甚至直接不能被系统正常加载。所以这次最终固定下来的方案是：

1. `pkg-config-lite`
2. `libvips` 官方 Windows 开发包
3. `llvm-mingw` 的 UCRT 工具链

## 为什么不是随便装一个 GCC 就行

这里最容易踩坑。

Windows 下不同编译器工具链，背后绑定的 C 运行时并不完全一样。你可以把它粗略理解成：大家都叫“能编 C 的工具”，但它们生成出来的程序，不一定能和同一套第三方 DLL 顺利协作。

这次实际验证过：

1. 机器上原本存在的 `TDM-GCC` 能参与编译。
2. 但配合这套 `libvips` 二进制时，最后生成的 Go 程序虽然能 `go build` 成功，运行却不可靠。
3. 换成 `llvm-mingw UCRT` 后，构建和启动都正常。

所以手动安装时，不建议自己临场换别的 GCC 试运气。先把已验证的这套打通，再谈替换。

## 手动安装步骤

下面按“从零装起”的顺序来。

### 1. 安装 pkg-config

`govips` 在编译阶段会调用 `pkg-config`，用它读取 `.pc` 文件，决定要去哪里找头文件和链接库。

这次用的是 Chocolatey 提供的 `pkgconfiglite`：

```powershell
choco install pkgconfiglite -y
```

安装后通常会得到这个可执行文件：

```text
C:\ProgramData\chocolatey\bin\pkg-config.exe
```

这一步的意义很简单：以后 Go 在编译 `govips` 时，不是凭空猜 libvips 在哪，而是问 `pkg-config`。

### 2. 下载 libvips 的 Windows 开发包

不要只装运行时 DLL，要下载带头文件和开发库的开发包。

这次验证使用的是：

```text
https://github.com/libvips/build-win64-mxe/releases/download/v8.18.2/vips-dev-x64-web-8.18.2.zip
```

下载后解压到一个稳定位置。这个仓库里放在：

```text
.tools\vips
```

解压完你至少要看到这些东西：

1. `.tools\vips\bin` 里有 `vips.exe` 和一批 DLL。
2. `.tools\vips\lib` 里有 `libvips.lib`、`libglib-2.0.lib` 这类导入库。
3. `.tools\vips\lib\pkgconfig` 里有 `.pc` 文件。

这一步的意义是把“真正干活的 C 库”准备好。`govips` 只是 Go 封装，图像处理能力还是来自 `libvips`。

### 3. 理解并检查 `.pc` 文件

`.pc` 文件可以理解成给编译器看的说明书。它会告诉 `pkg-config`：

1. 头文件目录在哪。
2. 库文件目录在哪。
3. 链接时应该加哪些参数。

这次实际用到的关键文件是：

1. `.tools\vips\lib\pkgconfig\vips.pc`
2. `.tools\vips\lib\pkgconfig\glib-2.0.pc`
3. `.tools\vips\lib\pkgconfig\gio-2.0.pc`
4. `.tools\vips\lib\pkgconfig\gobject-2.0.pc`

在这个项目里，`vips.pc` 需要保持一个比较保守的状态：

```text
Libs: -L${libdir} -lvips
Libs.private:
```

为什么要注意这行？因为 Windows 上某些 `pkg-config` 实现会把不该带进来的私有链接参数也带出来，结果把原本不需要的库一股脑塞给链接器，最后出现看起来莫名其妙的错误。

说白了，这一步是在避免“工具太热心，反而多做了错误的事”。

### 4. 下载并解压 llvm-mingw UCRT 工具链

这一步是解决“哪个 C 编译器来给 cgo 收尾”的问题。

这次验证使用的是：

```text
https://github.com/mstorsjo/llvm-mingw/releases/download/20260421/llvm-mingw-20260421-ucrt-x86_64.zip
```

解压后放在：

```text
.tools\llvm-mingw\llvm-mingw-20260421-ucrt-x86_64
```

你真正需要确认存在的是：

1. `.tools\llvm-mingw\llvm-mingw-20260421-ucrt-x86_64\bin\x86_64-w64-mingw32-gcc.exe`
2. `.tools\llvm-mingw\llvm-mingw-20260421-ucrt-x86_64\bin\x86_64-w64-mingw32-g++.exe`
3. `.tools\llvm-mingw\llvm-mingw-20260421-ucrt-x86_64\bin\clang.exe`

这里的重点不是“名字里有 gcc 还是 clang”，而是这整套工具链和这次下载的 Windows `libvips` 二进制实际验证过能配合工作。

### 5. 补齐 MinGW 风格链接器要认的 `.a` 导入库

这一点很容易被忽略。

`libvips` 压缩包里通常有 `.lib` 导入库，但 `mingw` 风格链接器更习惯找 `.a`。这次就是在这里踩过坑，所以最终做法是把几份关键导入库补成 `.a` 名字。

在 `.tools\vips\lib` 里，至少保证下面这些名字都存在：

1. `libvips.a`
2. `libglib-2.0.a`
3. `libgobject-2.0.a`
4. `libgio-2.0.a`

如果压缩包里只有 `.lib`，可以直接复制一份改名成 `.a`。这不是在伪造库内容，而是在给链接器一个它愿意识别的入口名。

### 6. 把编译环境固定到项目级，而不是系统级

这一步是为了减少污染。

不建议把所有路径都硬塞进系统环境变量，因为几个月后你很容易忘记自己改过什么。更稳妥的做法是：只在这个项目的构建任务里设置需要的变量。

这次项目里实际固定的核心变量有：

1. `CC` 指向 `llvm-mingw` 的 `x86_64-w64-mingw32-gcc.exe`
2. `CXX` 指向 `x86_64-w64-mingw32-g++.exe`
3. `PKG_CONFIG` 指向 Chocolatey 安装的 `pkg-config.exe`
4. `PKG_CONFIG_PATH` 和 `PKG_CONFIG_LIBDIR` 指向 `.tools\vips\lib\pkgconfig`
5. `CGO_LDFLAGS` 包含 `.tools\vips\lib`
6. `PATH` 里临时加入 `llvm-mingw\bin` 和 `vips\bin`

这样做的好处是：

1. 项目能自己描述依赖。
2. 你不用把系统 PATH 改得越来越脏。
3. 以后排查问题时，边界很清楚。

### 7. 手动验证安装是否成功

安装完以后，不要直接相信“看起来应该行了”，而是按顺序做验证。

第一步，检查 `pkg-config` 能不能认出 `vips`：

```powershell
pkg-config --modversion vips
```

如果它返回版本号，比如 `8.18.2`，说明 `.pc` 路径至少通了。

第二步，检查 `libvips` 自己的可执行文件能不能跑：

```powershell
.tools\vips\bin\vips.exe --version
```

如果这一条都跑不起来，就不要急着怪 Go，先把 libvips 本身修好。

第三步，清掉 Go 的编译缓存再重编：

```powershell
go clean -cache
go build -o target\debug_bin\govips-win.exe .
```

为什么要 `go clean -cache`？因为前面如果曾经在错误环境里编过，Go 可能复用旧结果，导致你明明已经修好了配置，输出却还像没变一样。

第四步，启动程序时确保运行时 PATH 里能找到 libvips 的 DLL。

如果构建能过、启动也能过，这条链才算真正打通。

## 遇到问题时，优先这样判断

### 报错里直接说找不到 `pkg-config`

先看 `pkg-config.exe` 有没有装好，以及 `PKG_CONFIG` 或 PATH 有没有指到它。

### `pkg-config --modversion vips` 不通

先看 `.tools\vips\lib\pkgconfig` 是否存在，再看 `PKG_CONFIG_PATH` 和 `PKG_CONFIG_LIBDIR` 是否指到了那里。

### 能编译，不能运行

优先怀疑 C 工具链不兼容，或者运行时 PATH 没带上 `libvips` 的 DLL 目录。这次最典型的例子，就是旧的 `TDM-GCC` 路径参与了构建，但最终不适合作为这个项目的原生 Windows 工具链。

### 明明改好了，结果还是老报错

先 `go clean -cache`，再重新编。

## 最后给一个朴素判断标准

如果你已经满足下面 4 条，基本就说明 Windows 原生环境搭好了：

1. `pkg-config --modversion vips` 能返回版本号。
2. `.tools\vips\bin\vips.exe --version` 能运行。
3. `go build` 能通过。
4. 生成出来的 exe 能启动。

做到这一步，`govips` 在 Windows 上就不是“理论可行”，而是“项目里已经能正常工作”。