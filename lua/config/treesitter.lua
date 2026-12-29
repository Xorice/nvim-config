local treesitter = require('nvim-treesitter')
local dependencies = require('dependencies')
local platform = require('platform')
local progress = require('bread.install_progress')
local info = require('bread.deps_info')

-- Windows CLI builds default to MSVC even when only GCC/Clang is installed.
-- Pass our available compiler to tree-sitter, keeping an explicit user choice.
if platform.windows and (vim.env.CC or '') == '' then
    vim.env.CC = platform.find({ 'gcc', 'clang', 'cc', 'cl' })
end

dependencies.setup()
require('bread.startup').checkpoint()
dependencies.parsers_ready = false
treesitter.setup({})
local luau = require('bread.luau_parser')
vim.api.nvim_create_autocmd('User', {
    group = vim.api.nvim_create_augroup('BreadLuauParser', { clear = true }),
    pattern = 'TSUpdate', callback = luau.configure,
})

local function highlight(buf)
    -- Parsers may still be downloading on the first launch; retry after installation.
    pcall(vim.treesitter.start, buf)
end

vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('BreadTreesitter', { clear = true }),
    callback = function(event) highlight(event.buf) end,
})

local installing = false
local function install_parsers()
    if installing then return end
    info.clear('Tree-sitter')
    dependencies.parsers_ready = false
    local function pending()
        local installed = treesitter.get_installed('parsers')
        return vim.tbl_filter(function(lang)
            return not vim.tbl_contains(installed, lang) or (lang == 'luau' and not luau.current())
        end, dependencies.parsers)
    end
    local requested = pending()
    if #requested == 0 then
        dependencies.parsers_ready = true
        progress.clear('parsers')
        return
    end
    progress.begin('parsers', 'Parsers', #dependencies.parsers)
    if vim.fn.executable('tree-sitter') == 0 or not platform.find({ 'gcc', 'clang', 'cc', 'cl' }) then
        progress.finish('parsers', 1)
        info.fail('Tree-sitter', '缺少 Tree-sitter CLI 或 C 编译器', '运行 :BootstrapDeps 和 :InstallTools 重试。')
        return
    end
    local function report()
        local missing = pending()
        local detail = #missing > 0 and 'pending: ' .. table.concat(missing, ', ', 1, math.min(2, #missing)) or ''
        if #missing > 2 then detail = detail .. ' +' .. (#missing - 2) end
        progress.update('parsers', #dependencies.parsers - #missing, detail)
        return missing
    end
    installing = true
    local watching = true
    local function monitor()
        if not watching then return end
        report()
        vim.defer_fn(monitor, 200)
    end
    monitor()
    treesitter.install(requested, { force = true }):await(function(err, success)
        vim.schedule(function()
            watching = false
            installing = false
            local missing = report()
            progress.finish('parsers', (err or success == false) and math.max(1, #missing) or #missing)
            if err or success == false or #missing > 0 then
                info.fail('Tree-sitter', err or '解析器安装未完成', '待检查 ' .. table.concat(missing, ', ')
                    .. '。运行 :messages 查看编译输出，:InstallTools 重试。')
                return
            end
            dependencies.parsers_ready = true
            for _, buf in ipairs(vim.api.nvim_list_bufs()) do
                if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype ~= '' then highlight(buf) end
            end
        end)
    end)
end

vim.api.nvim_create_user_command('InstallTools', function()
    dependencies.ensure(install_parsers)
end, { desc = '安装缺失的 LSP、调试器、Tree-sitter CLI 和语法解析器' })

if vim.env.NVIM_NO_INSTALL ~= '1' then dependencies.ensure(install_parsers) end

for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype ~= '' then highlight(buf) end
end
