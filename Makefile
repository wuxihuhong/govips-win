.DEFAULT_GOAL := help

.PHONY: help dirs target-dir deps deps-pkgconfig deps-vips deps-llvm deps-normalize-pc deps-import-libs doctor build rebuild run clean clean-report clean-conservative clean-safe clean-tools clean-system-pkgconfig clean-all

POWERSHELL := powershell -NoProfile -ExecutionPolicy Bypass -Command

WORKSPACE := $(CURDIR)
TOOLS_DIR := $(WORKSPACE)/.tools
TARGET_DIR := $(WORKSPACE)/target/debug_bin
BIN := $(TARGET_DIR)/govips-win.exe

VIPS_VERSION := 8.18.2
VIPS_URL := https://github.com/libvips/build-win64-mxe/releases/download/v$(VIPS_VERSION)/vips-dev-x64-web-$(VIPS_VERSION).zip
VIPS_ZIP := $(TOOLS_DIR)/vips.zip
VIPS_DIR := $(TOOLS_DIR)/vips
VIPS_BIN := $(VIPS_DIR)/bin
VIPS_LIB := $(VIPS_DIR)/lib
VIPS_PKGCONFIG := $(VIPS_LIB)/pkgconfig
VIPS_PC := $(VIPS_PKGCONFIG)/vips.pc

LLVM_VERSION := 20260421
LLVM_DIRNAME := llvm-mingw-$(LLVM_VERSION)-ucrt-x86_64
LLVM_URL := https://github.com/mstorsjo/llvm-mingw/releases/download/$(LLVM_VERSION)/$(LLVM_DIRNAME).zip
LLVM_ZIP := $(TOOLS_DIR)/llvm-mingw.zip
LLVM_BASE := $(TOOLS_DIR)/llvm-mingw
LLVM_DIR := $(LLVM_BASE)/$(LLVM_DIRNAME)
LLVM_BIN := $(LLVM_DIR)/bin
CC_PATH := $(LLVM_BIN)/x86_64-w64-mingw32-gcc.exe
CXX_PATH := $(LLVM_BIN)/x86_64-w64-mingw32-g++.exe

PKG_CONFIG := C:/ProgramData/chocolatey/bin/pkg-config.exe

define ps
@$(POWERSHELL) "& { $$ErrorActionPreference = 'Stop'; $(1) }"
endef

define build_env
$$env:CC = '$(CC_PATH)'; \
$$env:CXX = '$(CXX_PATH)'; \
$$env:CGO_ENABLED = '1'; \
$$env:CGO_CFLAGS = ''; \
$$env:CGO_CPPFLAGS = ''; \
$$env:CGO_CXXFLAGS = ''; \
$$env:CGO_LDFLAGS = '-L$(VIPS_LIB)'; \
$$env:PKG_CONFIG = '$(PKG_CONFIG)'; \
$$env:PKG_CONFIG_PATH = '$(VIPS_PKGCONFIG)'; \
$$env:PKG_CONFIG_LIBDIR = '$(VIPS_PKGCONFIG)'; \
$$env:VIPS_HOME = '$(VIPS_DIR)'; \
$$env:PATH = '$(LLVM_BIN);$(VIPS_BIN);' + $$env:PATH;
endef

help:
	@echo Available targets:
	@echo   deps                  Prepare pkg-config, libvips, llvm-mingw, pc file, and import libs
	@echo   doctor                Verify the native Windows govips toolchain
	@echo   build                 Build target/debug_bin/govips-win.exe
	@echo   rebuild               Clean Go cache and rebuild the executable
	@echo   run                   Build and run the executable with the correct PATH
	@echo   clean                 Conservative cleanup alias
	@echo   clean-report          Show cleanup scope and current existence state
	@echo   clean-conservative    Remove failed winget temp, workspace zip caches, and build output
	@echo   clean-safe            clean-conservative plus Go build cache
	@echo   clean-tools           Remove workspace-local vips and llvm-mingw toolchains
	@echo   clean-system-pkgconfig Uninstall pkgconfiglite with Chocolatey
	@echo   clean-all             Full teardown: safe cleanup, toolchains, and pkgconfiglite

dirs:
	$(call ps, New-Item -ItemType Directory -Path '$(TOOLS_DIR)' -Force | Out-Null )

target-dir:
	$(call ps, New-Item -ItemType Directory -Path '$(TARGET_DIR)' -Force | Out-Null )

deps: deps-pkgconfig deps-vips deps-llvm deps-normalize-pc deps-import-libs

deps-pkgconfig:
	$(call ps, if (Test-Path '$(PKG_CONFIG)') { Write-Host 'pkg-config ready: $(PKG_CONFIG)'; return }; if (-not (Get-Command choco -ErrorAction SilentlyContinue)) { throw 'Chocolatey is required to install pkgconfiglite automatically.' }; choco install pkgconfiglite -y; if (-not (Test-Path '$(PKG_CONFIG)')) { throw 'pkgconfiglite install failed.' } )

deps-vips: dirs
	$(call ps, if (-not (Test-Path '$(VIPS_ZIP)')) { Write-Host 'Downloading libvips'; Invoke-WebRequest -Uri '$(VIPS_URL)' -OutFile '$(VIPS_ZIP)' } else { Write-Host 'Reusing $(VIPS_ZIP)' }; if (-not (Test-Path '$(VIPS_DIR)')) { $$temp = Join-Path '$(TOOLS_DIR)' '_extract_vips'; if (Test-Path $$temp) { Remove-Item -Path $$temp -Recurse -Force }; Expand-Archive -Path '$(VIPS_ZIP)' -DestinationPath $$temp -Force; $$source = Get-ChildItem -Path $$temp -Directory | Select-Object -First 1; if (-not $$source) { throw 'Could not find extracted libvips directory.' }; Move-Item -Path $$source.FullName -Destination '$(VIPS_DIR)'; Remove-Item -Path $$temp -Recurse -Force } else { Write-Host 'Reusing extracted libvips' } )

deps-llvm: dirs
	$(call ps, New-Item -ItemType Directory -Path '$(LLVM_BASE)' -Force | Out-Null; if (-not (Test-Path '$(LLVM_ZIP)')) { Write-Host 'Downloading llvm-mingw'; Invoke-WebRequest -Uri '$(LLVM_URL)' -OutFile '$(LLVM_ZIP)' } else { Write-Host 'Reusing $(LLVM_ZIP)' }; if (-not (Test-Path '$(LLVM_DIR)')) { Expand-Archive -Path '$(LLVM_ZIP)' -DestinationPath '$(LLVM_BASE)' -Force; if (-not (Test-Path '$(LLVM_DIR)')) { throw 'Could not find extracted llvm-mingw directory.' } } else { Write-Host 'Reusing extracted llvm-mingw' } )

deps-normalize-pc:
	$(call ps, if (-not (Test-Path '$(VIPS_PC)')) { throw 'Missing vips.pc. Run make deps-vips first.' }; $$content = Get-Content -Path '$(VIPS_PC)' -Raw; $$updated = [regex]::Replace($$content, '^Libs\.private:.*$$', 'Libs.private:', 'Multiline'); Set-Content -Path '$(VIPS_PC)' -Value $$updated -NoNewline )

deps-import-libs:
	$(call ps, $$pairs = @(@{ Lib = 'libvips.lib'; A = 'libvips.a' }, @{ Lib = 'libglib-2.0.lib'; A = 'libglib-2.0.a' }, @{ Lib = 'libgobject-2.0.lib'; A = 'libgobject-2.0.a' }, @{ Lib = 'libgio-2.0.lib'; A = 'libgio-2.0.a' }); foreach ($$pair in $$pairs) { $$libPath = Join-Path '$(VIPS_LIB)' $$pair.Lib; $$aPath = Join-Path '$(VIPS_LIB)' $$pair.A; if (-not (Test-Path $$libPath)) { throw \"Missing import library: $$libPath\" }; if (-not (Test-Path $$aPath)) { Copy-Item -Path $$libPath -Destination $$aPath; Write-Host \"Created $$($$pair.A)\" } else { Write-Host \"Reusing $$($$pair.A)\" } } )

doctor: deps
	$(call ps, if (-not (Test-Path '$(CC_PATH)')) { throw 'Missing compiler: $(CC_PATH)' }; if (-not (Test-Path '$(CXX_PATH)')) { throw 'Missing compiler: $(CXX_PATH)' }; $(build_env) & '$(PKG_CONFIG)' --modversion vips; & '$(VIPS_BIN)/vips.exe' --version; Write-Host 'CC=' $$env:CC; Write-Host 'CXX=' $$env:CXX )

build: deps target-dir
	$(call ps, $(build_env) go build -o '$(BIN)' . )

rebuild: deps target-dir
	$(call ps, $(build_env) go clean -cache; go build -o '$(BIN)' . )

run: build
	$(call ps, $(build_env) & '$(BIN)' )

clean: clean-conservative

clean-report:
	$(call ps, $$items = New-Object System.Collections.Generic.List[object]; $$wingetTemp = Join-Path $$env:LOCALAPPDATA 'Temp\WinGet'; if (Test-Path $$wingetTemp) { $$matches = Get-ChildItem -Path $$wingetTemp -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { $$_.FullName -match 'MartinStorsjo\.LLVM-MinGW\.UCRT' -or $$_.FullName -match 'llvm-mingw' -or $$_.FullName -match 'LLVM-MinGW' } | Select-Object -ExpandProperty FullName -Unique; foreach ($$match in $$matches) { $$items.Add([pscustomobject]@{ Category='Failed winget attempt cache'; Risk='safe'; Exists=(Test-Path $$match); Target=$$match }) } }; $$manifest = Join-Path $$env:LOCALAPPDATA 'Temp\WinGet\cache\V2_M\Microsoft.Winget.Source_8wekyb3d8bbwe\manifests\m\MartinStorsjo\LLVM-MinGW'; $$items.Add([pscustomobject]@{ Category='Failed winget attempt cache'; Risk='safe'; Exists=(Test-Path $$manifest); Target=$$manifest }); foreach ($$path in @('$(VIPS_ZIP)','$(LLVM_ZIP)')) { $$items.Add([pscustomobject]@{ Category='Workspace archive cache'; Risk='safe'; Exists=(Test-Path $$path); Target=$$path }) }; $$items.Add([pscustomobject]@{ Category='Build output'; Risk='safe'; Exists=(Test-Path '$(BIN)'); Target='$(BIN)' }); $$goCache = (go env GOCACHE).Trim(); if ($$goCache) { $$items.Add([pscustomobject]@{ Category='Go build cache'; Risk='optional'; Exists=(Test-Path $$goCache); Target=$$goCache }) }; foreach ($$path in @('$(VIPS_DIR)','$(LLVM_BASE)')) { $$items.Add([pscustomobject]@{ Category='Workspace native toolchain'; Risk='high'; Exists=(Test-Path $$path); Target=$$path }) }; $$items.Add([pscustomobject]@{ Category='System package'; Risk='high'; Exists=(Test-Path '$(PKG_CONFIG)'); Target='choco uninstall pkgconfiglite -y' }); $$items | Sort-Object Category, Target | Format-Table Category, Risk, Exists, Target -AutoSize )

clean-conservative:
	$(call ps, $$wingetTemp = Join-Path $$env:LOCALAPPDATA 'Temp\WinGet'; if (Test-Path $$wingetTemp) { $$matches = Get-ChildItem -Path $$wingetTemp -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { $$_.FullName -match 'MartinStorsjo\.LLVM-MinGW\.UCRT' -or $$_.FullName -match 'llvm-mingw' -or $$_.FullName -match 'LLVM-MinGW' } | Select-Object -ExpandProperty FullName -Unique; foreach ($$match in ($$matches | Sort-Object -Descending)) { if (Test-Path $$match) { Remove-Item -Path $$match -Recurse -Force -ErrorAction SilentlyContinue; Write-Host \"REMOVED $$match\" } } }; $$manifest = Join-Path $$env:LOCALAPPDATA 'Temp\WinGet\cache\V2_M\Microsoft.Winget.Source_8wekyb3d8bbwe\manifests\m\MartinStorsjo\LLVM-MinGW'; if (Test-Path $$manifest) { Remove-Item -Path $$manifest -Recurse -Force; Write-Host \"REMOVED $$manifest\" }; foreach ($$path in @('$(VIPS_ZIP)','$(LLVM_ZIP)','$(BIN)')) { if (Test-Path $$path) { Remove-Item -Path $$path -Recurse -Force; Write-Host \"REMOVED $$path\" } else { Write-Host \"SKIP $$path\" } } )

clean-safe: clean-conservative
	$(call ps, $$goCache = (go env GOCACHE).Trim(); if ($$goCache -and (Test-Path $$goCache)) { Remove-Item -Path $$goCache -Recurse -Force; Write-Host \"REMOVED $$goCache\" } else { Write-Host 'SKIP go build cache' } )

clean-tools:
	$(call ps, foreach ($$path in @('$(VIPS_DIR)','$(LLVM_BASE)')) { if (Test-Path $$path) { Remove-Item -Path $$path -Recurse -Force; Write-Host \"REMOVED $$path\" } else { Write-Host \"SKIP $$path\" } } )

clean-system-pkgconfig:
	$(call ps, if (-not (Get-Command choco -ErrorAction SilentlyContinue)) { throw 'Chocolatey is required to uninstall pkgconfiglite.' }; if (Test-Path '$(PKG_CONFIG)') { choco uninstall pkgconfiglite -y } else { Write-Host 'SKIP pkgconfiglite' } )

clean-all: clean-safe clean-tools clean-system-pkgconfig