# 🍞 面包 NVIM (Nightly)

面向 Lua / LÖVE / Roblox，以及 C/C++、Python 的 Neovim 配置，支持 Windows / Linux。

![面包 NVIM 预览](docs/readme-preview.gif)

## 主要特性

- 自动识别普通 Lua、LÖVE、独立 Luau 和 Roblox 项目，分别提供对应的 API 提示。
- LSP、补全和语法高亮；支持 C/C++、Python 编译运行与调试，以及 Lua / LÖVE 运行。
- Dark 2026 透明主题、文件树、项目搜索、Git 标记和状态栏。
- Mason 自动安装语言工具，状态栏显示后台安装与工作区加载进度。
- 可选 Codeium AI 补全，持久撤销和外部文件修改自动重载。

## 安装

需要 **Git、Neovim 0.12+（含 `vim.pack`）和可访问 GitHub 的网络**。

Windows PowerShell：

```powershell
git clone https://github.com/Xorice/nvim-config "$env:LOCALAPPDATA\nvim"
nvim
```

Linux：

```sh
git clone https://github.com/Xorice/nvim-config "${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
nvim
```

首次启动按提示安装缺失的系统依赖，完成后重启，继续安装插件、语言工具和解析器。`:Mason` 查看语言工具安装状态。已有配置更新后重启 Neovim 即可。

终端请使用 Nerd Font 显示图标。AI 首次使用运行 `:Codeium Auth` 登录；LÖVE 和 Rojo 按项目需要自行安装并加入 PATH。

## Linux 上用 Devbox 开发 Roblox

项目已包含 [Devbox 配置](devbox.json) 时，新设备只需安装 [Devbox](https://www.jetify.com/docs/devbox/configuration)，在游戏仓库根目录执行以下命令。其他项目可用 `,pi` 创建模板，已有 Devbox 配置时手动合并包、环境变量和启动钩子。

```sh
devbox shell
# 首次进入有 wally.toml 的项目时安装项目依赖
wally install
nvim .
```

首次进入时从 `Xorice/nvim-config` 的 `main` 分支浅克隆配置到项目的 `.devbox/nvim/config/bread-nvim`。已有目录不会被覆盖或自动更新。每个项目独立保存配置、历史记录和运行缓存，后两者分别位于 `.devbox/nvim/state/` 和 `.devbox/nvim/cache/`。

插件、解析器、Mason 工具和 Roblox API 定义共享 `${XDG_DATA_HOME:-$HOME/.local/share}/bread-nvim/`。首次安装需要联网，后续项目复用已有依赖。共享项目应保持插件锁文件一致，升级依赖会影响其他项目。旧的 `.devbox/nvim/data/` 保留在原处，不会自动迁移或删除。

在 Devbox 的 Bash 或 sh 中直接运行 `nvim`。启动函数只给编辑器及其子进程设置环境，Shell 中单独执行的 Git 沿用原配置。用 `type nvim` 检查函数是否生效，直接调用二进制路径会绕过它。

在项目根目录运行 `git -C .devbox/nvim/config/bread-nvim pull --ff-only` 更新配置。旧版配置缺少精简模式时会暂停自动安装。请将 `/.devbox/` 加入项目的 `.gitignore`，清理目录前备份本地修改和撤销历史。示例使用 Rojo 7.7.1 和 Wally 0.3.2，首次解析后可将 `devbox.lock` 随项目提交。

`BREAD_PROFILE=luau` 启用精简模式。仅自动安装 Luau 解析器，优先复用 PATH 中的 Tree-sitter CLI 和 luau-lsp 1.70.1 以上版本（含 1.70.1）。缺失时由 Mason 补装。精简模式跳过系统安装脚本、AI 和其他语言工具，调试插件首次使用时下载。退出 Devbox 后默认恢复完整模式。

## 常用操作

**Leader 为 `,`**。

| 按键 | 功能 |
| --- | --- |
| `,e` | 切换文件树 |
| `,n` | 切换当前窗口的相对行号 |
| `Ctrl+P` | 查找项目文件 |
| `,fg` / `,fw` | 项目全文搜索 / 搜索当前单词 |
| `Ctrl+S` | 保存 |
| `gcc` / `gc` | 注释当前行 / 选区 |
| `K` | 查看说明，再按一次进入说明窗口 |
| `Tab` / `Enter` | 接受补全；没有候选时使用原按键行为 |
| `Ctrl+F` | 接受 AI 建议 |
| `,cf` | 手动格式化当前文件 |
| `,rc` / `,rs` / `,ro` | 运行 / 停止 / 查看运行输出 |
| `,lr` | 运行 LÖVE 项目 |
| `,r` / `,b` | 开始或继续调试 / 切换断点 |
| `,di` / `,do` | 调试进入 / 步过 |
| `,du` / `,dq` | 切换调试界面 / 结束调试 |
| `,pi` / `,pp` | 初始化项目菜单 / 查看项目环境 |
| `,gb` / `,gs` | Git 分支图 / Git 状态 |
| `,m` | Markdown 预览 |
| `zR` / `zM` | 展开 / 折叠全部 |

Lua 项目通常自动识别，`:LuaProjectInfo` 查看当前环境。需要初始化时使用 `:LuaProjectInit love` 等命令，支持 `lua`、`love`、`luau`、`roblox`；已有配置不会覆盖。Roblox 代码在 Studio 中运行，编辑器负责提示与 sourcemap。

## 检查与维护

```vim
:DepsInfo
:checkhealth bread
:BootstrapDeps
:InstallTools
:Mason
:MasonLog
```

`BootstrapDeps` 补系统依赖，`InstallTools` 重试语言工具和解析器安装，`UpdateTools` 主动更新语言工具。插件更新、完整快捷键、项目环境和网络排障见[详细使用说明](docs/usage.md)。

[预览图复现](docs/README.md)
