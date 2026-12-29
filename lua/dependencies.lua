local M = {}
local progress = require('bread.install_progress')
local info = require('bread.deps_info')
local retry = '运行 :MasonLog 查看日志，:InstallTools 重试。'

M.packages = { 'lua-language-server', 'clangd', 'pyright', 'luau-lsp', 'codelldb', 'debugpy', 'tree-sitter-cli' }
M.parsers = { 'lua', 'luau', 'c', 'cpp', 'python', 'markdown', 'markdown_inline', 'vim', 'vimdoc', 'query' }
local light = require('platform').light
if light then
    M.packages = {}
    M.parsers = { 'luau' }
    local path = vim.fn.exepath('luau-lsp')
    if path ~= '' then
        local result = vim.system({ path, '--version' }, { text = true }):wait(1500)
        local version = (result.stdout or ''):match('%d+%.%d+%.%d+')
        if version and not vim.version.lt(version, '1.71.0') then M.luau = path end
    end
    if not M.luau then table.insert(M.packages, 'luau-lsp') end
    if vim.fn.executable('tree-sitter') == 0 then table.insert(M.packages, 'tree-sitter-cli') end
end

local function outdated_luau()
    local path = vim.fs.joinpath(vim.fn.stdpath('data'), 'mason', 'packages', 'luau-lsp', 'mason-receipt.json')
    local ok, receipt = pcall(function() return vim.json.decode(table.concat(vim.fn.readfile(path), '\n')) end)
    local id = ok and receipt.source and receipt.source.id or ''
    local version = id:match('@v?(%d+%.%d+%.%d+)$')
    return not version or vim.version.lt(version, '1.71.0')
end

function M.ensure(callback, update)
    if M.running then
        if update then vim.notify('工具安装任务正在运行，请完成后再执行 :UpdateTools。') end
        return
    end
    -- Installed tools work offline. Only load/refresh the registry when needed.
    if not update or #M.packages == 0 then
        local ready = M.luau ~= nil or not outdated_luau()
        for _, name in ipairs(M.packages) do
            ready = ready and vim.fn.filereadable(vim.fs.joinpath(vim.fn.stdpath('data'),
                'mason', 'packages', name, 'mason-receipt.json')) == 1
        end
        if ready then
            progress.clear('tools')
            if callback then vim.schedule(callback) end
            return
        end
    end
    M.running = true
    progress.begin('tools', 'Tools', #M.packages)
    progress.update('tools', 0, 'registry')
    if update then vim.notify('正在更新 Mason 工具；:Mason 查看进度。') end
    local registry = require('mason-registry')
    registry.refresh(vim.schedule_wrap(function(ok, result)
        if not ok then
            M.running = false
            progress.finish('tools', 1)
            info.fail('Mason registry 下载', result, retry)
            return
        end
        info.clear('Mason registry 下载')
        local pending, failed, active = #M.packages, 0, {}
        local function report()
            local names = vim.tbl_keys(active)
            table.sort(names)
            local detail = table.concat(names, ', ', 1, math.min(2, #names))
            if #names > 2 then detail = detail .. ' +' .. (#names - 2) end
            progress.update('tools', #M.packages - pending, detail, failed)
        end
        local function finished(name, failure)
            active[name] = nil
            if not failure then info.clear(name) end
            if failure then failed = failed + 1 end
            pending = pending - 1
            report()
            if pending == 0 then
                M.running = false
                progress.finish('tools', failed)
                if update and failed == 0 then vim.notify('Mason 工具更新完成，请重启 Neovim。') end
                if callback then vim.schedule(callback) end
            end
        end
        for _, name in ipairs(M.packages) do
            local found, package = pcall(registry.get_package, name)
            if not found then
                info.fail(name, package, '运行 :MasonUpdate 刷新索引，再用 :InstallTools 重试。')
                finished(name, true)
            elseif package:is_installed() and not update and not (name == 'luau-lsp' and outdated_luau()) then
                finished(name)
            else
                local success, failure
                local settled = false
                local function done(failed_install)
                    if settled then return end
                    settled = true
                    package:off('install:success', success)
                    package:off('install:failed', failure)
                    finished(name, failed_install)
                end
                success = vim.schedule_wrap(function() done() end)
                failure = vim.schedule_wrap(function(reason)
                    info.fail(name, reason, retry)
                    done(true)
                end)
                package:once('install:success', success)
                package:once('install:failed', failure)
                active[name] = true
                report()
                if not package:is_installing() then
                    local started, err = pcall(package.install, package)
                    if not started then failure(err) end
                end
            end
        end
    end))
end

function M.setup()
    if M.configured then return end
    M.configured = true
    require('mason').setup({ PATH = light and 'append' or 'prepend' })
    vim.api.nvim_create_user_command('UpdateTools', function() M.ensure(nil, true) end,
        { desc = '主动更新 Mason 语言服务和调试器到当前稳定版' })
end

return M
