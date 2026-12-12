-- Linux: nvim -u NONE --headless -l scripts/linux-luau-smoke.lua
vim.opt.runtimepath:prepend(vim.fn.getcwd())
vim.env.BREAD_PROFILE = 'luau'
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, 'p')
vim.fn.writefile({ '#!/bin/sh', 'echo 1.70.1' }, dir .. '/luau-lsp')
vim.fn.writefile({ '#!/bin/sh', 'exit 0' }, dir .. '/tree-sitter')
vim.fn.writefile({
    '#!/bin/sh',
    '(trap "" TERM; echo ready > ready; exec sleep 20) &',
    'echo $! > child',
    'wait',
}, dir .. '/rojo')
for _, tool in ipairs({ 'luau-lsp', 'tree-sitter', 'rojo' }) do
    assert(vim.uv.fs_chmod(dir .. '/' .. tool, 493))
end
vim.env.PATH = dir .. ':' .. vim.env.PATH
local deps = require('dependencies')
assert(#deps.packages == 0 and vim.deep_equal(deps.parsers, { 'luau' }))
deps.ensure()
assert(not deps.running)
vim.fn.writefile({ '{"tree":{}}' }, dir .. '/default.project.json')
package.loaded['luau-lsp'] = { setup = function() end }
local lsp = require('project_lsp')
lsp.setup({})
lsp.setup_luau({})
local config = vim.lsp.config['luau-lsp']
local client = { id = 90001, config = { root_dir = dir }, settings = { ['luau-lsp'] = { sourcemap = {} } },
    is_stopped = function() return false end }
config.on_attach(client)
assert(vim.wait(2000, function() return vim.uv.fs_stat(dir .. '/ready') ~= nil end))
local child = tonumber(vim.fn.readfile(dir .. '/child')[1])
assert(vim.uv.kill(child, 0))
vim.api.nvim_exec_autocmds('VimLeavePre', { group = 'BreadProjectLsp' })
assert(vim.wait(1500, function()
    local stat = '/proc/' .. child .. '/stat'
    return vim.fn.filereadable(stat) == 0 or vim.fn.readfile(stat)[1]:find('%) Z ') ~= nil
end), 'Rojo child survived exit')
vim.fn.delete(dir, 'rf')
print('PASS: environment tool reuse and shutdown of TERM-resistant Rojo child')
