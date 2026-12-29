local M = {}
local revision = 'a8914d6c-bread-1'

function M.current()
    local dir = require('nvim-treesitter.config').get_install_dir('parser-info')
    local file = vim.fs.joinpath(dir, 'luau.revision')
    return vim.fn.filereadable(file) == 1 and vim.fn.readfile(file, '', 1)[1] == revision
end

-- nvim-treesitter reloads its parser table before each install/update.
-- Generate in a session-local directory, including for read-only configs.
local build
function M.configure()
    if not build then
        local source = assert(vim.api.nvim_get_runtime_file('vendor/luau/tree-sitter.json', false)[1])
        local dir = vim.fn.tempname()
        vim.fn.mkdir(vim.fs.joinpath(dir, 'src'), 'p')
        for _, file in ipairs({ 'tree-sitter.json', 'src/grammar.json', 'src/scanner.c' }) do
            assert(vim.uv.fs_copyfile(vim.fs.joinpath(vim.fs.dirname(source), file), vim.fs.joinpath(dir, file)))
        end
        build = dir
    end
    local parser = require('nvim-treesitter.parsers').luau
    parser.install_info = { path = build, revision = revision, generate = true }
    if vim.tbl_contains(require('nvim-treesitter').get_installed('parsers'), 'lua') then
        parser.requires = nil -- avoid forcing a rebuild of Lua when upgrading Luau
    end
end

return M
