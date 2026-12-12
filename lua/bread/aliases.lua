-- Translate a shared Rojo .config into a per-project Luau base config.
-- Only read literal alias entries. Never execute project modules.
local M = {}

local function resolve(tree, path)
    local node = tree
    for part in path:gmatch('[^/]+') do
        if type(node) ~= 'table' then return end
        node = node[part]
    end
    if type(node) == 'table' then return node['$path'] end
end

local function collect(info)
    local tree = vim.json.decode(table.concat(vim.fn.readfile(info.rojo), '\n')).tree
    if type(tree) ~= 'table' then return end
    local sources = {}
    local function visit(node)
        for key, child in pairs(node) do
            if type(child) == 'table' and key:sub(1, 1) ~= '$' then
                if key == '.config' and type(child['$path']) == 'string' then
                    sources[child['$path']] = true
                else visit(child) end
            end
        end
    end
    visit(tree)
    local files = vim.tbl_keys(sources)
    -- A workspace-wide base cannot represent different aliases per subtree.
    if #files ~= 1 then return end
    local source = vim.fs.joinpath(info.root, files[1])
    if not source:match('%.luau?$') or vim.fn.filereadable(source) == 0 then return end
    local aliases, inside = {}, false
    for _, line in ipairs(vim.fn.readfile(source)) do
        if inside then
            if line:match('^%s*}') then break end
            local name, path = line:match([=[^%s*([%w_]+)%s*=%s*["']@game/([^"']+)["']]=])
            if name then
                local target = resolve(tree, path)
                if type(target) == 'string' then
                    aliases[name] = vim.fs.normalize(vim.fs.joinpath(info.root, target))
                end
            end
        elseif line:match('^%s*aliases%s*=%s*{') then inside = true end
    end
    if next(aliases) then return vim.json.encode({ aliases = aliases }) end
end

function M.base(info)
    if not info.rojo then return end
    local ok, content = pcall(collect, info)
    if not ok or not content then return end
    local dir = vim.fs.joinpath(vim.fn.stdpath('cache'), 'bread', 'aliases')
    vim.fn.mkdir(dir, 'p')
    local file = vim.fs.joinpath(dir, vim.fn.sha256(info.rojo .. content) .. '.json')
    if vim.fn.filereadable(file) == 1 then return file end
    if vim.fn.writefile({ content }, file) == 0 then return file end
end

return M
