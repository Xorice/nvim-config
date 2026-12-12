local M = {}
local failures = {}

function M.clear(name)
    failures[name] = nil
end

function M.fail(name, reason, retry)
    local detail = type(reason) == 'table' and vim.inspect(reason, { depth = 3 }) or tostring(reason or '')
    detail = vim.trim(detail:gsub('%s+', ' ')):sub(-1200)
    local hint = ''
    local text = detail:lower()
    if text:find('resolve host') or text:find('enotfound') then hint = '检查 DNS 和代理设置。'
    elseif text:find('timeout') or text:find('timed out') then hint = '连接超时，检查下载地址和代理。'
    elseif text:find('certificate') then hint = '检查系统时间和 CA 证书。'
    elseif text:find('permission denied') then hint = '检查安装目录权限。'
    elseif text:find('no space') then hint = '检查剩余磁盘空间。' end
    failures[name] = name .. ' 失败  ' .. detail .. '\n' .. hint .. retry
    vim.notify(failures[name] .. '\n:DepsInfo 查看依赖状态', vim.log.levels.ERROR)
end

function M.show()
    local missing = require('bootstrap').missing()
    local light = require('platform').light
    local lines = {
        '环境  ' .. (light and 'Luau 精简模式' or '完整模式'),
        '系统工具  ' .. (#missing == 0 and '齐全' or '缺少 ' .. table.concat(missing, ', ')),
        light and '在项目目录运行 devbox install，再进入 devbox shell' or '运行 :BootstrapDeps 补系统依赖',
        '运行 :InstallTools 重试缺失工具与解析器，:MasonLog 查看下载日志，:messages 查看启动消息',
        '',
    }
    local deps = require('dependencies')
    if deps.luau then table.insert(lines, 'luau-lsp  ' .. deps.luau) end
    local ok, registry = pcall(require, 'mason-registry')
    for _, name in ipairs(deps.packages) do
        local found, installed = pcall(function() return ok and registry.is_installed(name) end)
        table.insert(lines, name .. '  ' .. (found and installed and '已安装' or '未就绪'))
    end
    for _, lang in ipairs(deps.parsers) do
        local loaded, parser = pcall(vim.treesitter.language.add, lang)
        table.insert(lines, lang .. ' parser  ' .. (loaded and parser and '可用' or '未就绪'))
    end
    for _, failure in pairs(failures) do
        table.insert(lines, '')
        vim.list_extend(lines, vim.split(failure, '\n'))
    end
    vim.cmd('botright new')
    vim.bo.buftype, vim.bo.bufhidden, vim.bo.swapfile = 'nofile', 'wipe', false
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.bo.modifiable = false
    vim.keymap.set('n', 'q', '<cmd>close<cr>', { buffer = true })
end

return M
