local M = {}
local api = vim.api

local function preview(lines, title, footer)
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = 'wipe'
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    local width = math.max(1, math.floor(vim.o.columns * 0.88))
    local height = math.max(1, math.floor(vim.o.lines * 0.75))
    local win = api.nvim_open_win(buf, true, {
        relative = 'editor', border = 'rounded', width = width, height = height,
        row = math.floor((vim.o.lines - height) / 2) - 1,
        col = math.floor((vim.o.columns - width) / 2) - 1,
        title = title, footer = footer, zindex = 60,
    })
    vim.wo[win].wrap = false
    vim.wo[win].cursorline = true
    vim.wo[win].foldenable = false
    for _, key in ipairs({ 'q', '<Esc>' }) do
        vim.keymap.set('n', key, '<Cmd>close<CR>', { buffer = buf, nowait = true })
    end
    return buf
end

local function git(root, args, callback)
    local origin = api.nvim_get_current_win()
    local cmd = { 'git', '--no-pager', '-C', root }
    vim.list_extend(cmd, args)
    vim.system(cmd, { text = true }, vim.schedule_wrap(function(result)
        if api.nvim_get_current_win() ~= origin then return end
        if result.code ~= 0 then
            vim.notify(vim.trim(result.stderr or 'Git failed'), vim.log.levels.WARN)
            return
        end
        local lines = vim.split(vim.trim(result.stdout or ''), '\n', { plain = true })
        if lines[1] == '' then return vim.notify('当前仓库还没有提交。') end
        callback(lines)
    end))
end

function M.open(root)
    if vim.fn.executable('git') == 0 then return vim.notify('未找到 Git。', vim.log.levels.WARN) end
    git(root, { 'log', '--graph', '--all', '--max-count=300', '--decorate=short',
        '--no-color', '--no-show-signature', '--format=%h%d  %s  · %an  %ar' }, function(lines)
        local buf = preview(lines, ' Git branches · ' .. vim.fs.basename(root) .. ' ',
            ' Enter 查看提交   / 搜索   q 关闭 ')
        vim.fn.matchadd('Comment', [[^[|/\ _.-]\+]])
        vim.fn.matchadd('Number', [[^[^a-f0-9]*\zs[a-f0-9]\{4,\}\>]])
        vim.fn.matchadd('Special', [[\x\{4,\} \zs([^)]*)]])
        vim.fn.matchadd('String', [[HEAD -> [^,)]\+]], 20)
        vim.keymap.set('n', '<CR>', function()
            local hash = api.nvim_get_current_line():match('^[^%x]*(%x+)')
            if not hash then return end
            git(root, { 'show', '--stat', '--format=medium', '--no-color', '--no-show-signature', hash, '--' },
                function(detail)
                    local info = preview(detail, ' Commit ' .. hash .. ' ', ' q 返回分支图 ')
                    vim.bo[info].filetype = 'git'
                end)
        end, { buffer = buf, desc = 'Preview Commit' })
    end)
end

return M
