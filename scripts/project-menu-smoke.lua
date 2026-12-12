-- nvim --headless "+luafile scripts/project-menu-smoke.lua"
local temp = vim.fn.tempname() .. ' menu & graph'
local api = vim.api
local function check()
    vim.fn.mkdir(temp, 'p')
    local function git(...)
        local cmd = { 'git', '-C', temp, '-c', 'user.name=Test', '-c', 'user.email=test@example.invalid',
            '-c', 'commit.gpgsign=false' }
        local result = vim.system(vim.list_extend(cmd, {...})):wait()
        assert(result.code == 0, result.stderr)
    end
    git('init', '-b', 'main')
    git('commit', '--allow-empty', '-m', 'initial')
    git('branch', 'side')
    git('commit', '--allow-empty', '-m', 'main update')
    git('switch', 'side')
    git('commit', '--allow-empty', '-m', 'side update')
    vim.cmd.edit(vim.fn.fnameescape(temp .. '/a.txt'))
    local function choose(kind)
        vim.ui.select = function(items, opts, callback)
            assert(opts.prompt:find(vim.fs.basename(temp), 1, true))
            for _, item in ipairs(items) do
                if item[1] == kind then return callback(item) end
            end
            callback(nil)
        end
        vim.fn.maparg(',pi', 'n', false, true).callback()
    end
    choose('cancel')
    assert(vim.fn.filereadable(temp .. '/devbox.json') == 0)
    choose('devbox')
    local path = temp .. '/devbox.json'
    assert(vim.json.decode(table.concat(vim.fn.readfile(path))).env.BREAD_PROFILE == 'luau')
    vim.fn.writefile({'keep'}, path)
    choose('devbox')
    assert(vim.fn.readfile(path)[1] == 'keep')
    choose('luau')
    assert(vim.fn.filereadable(temp .. '/.luaurc') == 1)
    local original = api.nvim_get_current_buf()
    vim.fn.maparg(',gb', 'n', false, true).callback()
    assert(vim.wait(4000, function() return api.nvim_get_current_buf() ~= original end))
    local graph = api.nvim_get_current_buf()
    local lines = api.nvim_buf_get_lines(graph, 0, -1, false)
    local history = table.concat(lines, '\n')
    print(history)
    assert(history:find('main',1,true) and history:find('side',1,true) and history:find('|',1,true))
    vim.fn.maparg('<CR>', 'n', false, true).callback()
    assert(vim.wait(4000, function() return api.nvim_get_current_buf() ~= graph end))
    assert(api.nvim_get_current_line():match('^commit '))
    vim.cmd.close()
    assert(api.nvim_get_current_buf() == graph)
    vim.cmd.close()
    assert(api.nvim_get_current_buf() == original)
end
local select = vim.ui.select
local ok,err=xpcall(check,debug.traceback)
vim.ui.select = select
vim.fn.delete(temp, 'rf')
if not ok then print(err); vim.cmd('cq') end
print('PASS: project menu, no overwrite, branch graph and commit details')
vim.cmd('qa!')
