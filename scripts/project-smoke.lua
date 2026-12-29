-- Run with NVIM_NO_INSTALL=1 NVIM_NO_BOOTSTRAP=1 NVIM_NO_AI=1.
-- Exercises real language servers, LÖVE, Rojo/Rokit and process cleanup.
local project = require('project')
local fixture = vim.fn.tempname() .. ' lua-project-check & paths'
local errors, warnings, output = {}, {}, ''
local trace = {}
local workspace_requests = 0
vim.api.nvim_create_autocmd('LspRequest', { callback = function(event)
    local request = event.data.request
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if request.type == 'pending' and request.method == 'workspace/diagnostic'
        and client and (client.name == 'luau-lsp' or client.name == 'luau_standard') then
        workspace_requests = workspace_requests + 1
    end
end })
local diagnosed = {}
vim.api.nvim_create_autocmd('DiagnosticChanged', { callback = function(event) diagnosed[event.buf] = true end })
local exit_codes = {}
vim.api.nvim_create_autocmd({ 'LspAttach', 'LspDetach' }, { callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    trace[#trace + 1] = { event.event, event.buf, client and client.name }
end })
local notify, jobstart, system = vim.notify, vim.fn.jobstart, vim.system
local show_message = vim.lsp.handlers['window/showMessage']
vim.lsp.handlers['window/showMessage'] = function(err, result, ctx, config)
    if result and result.type == 1 then errors[#errors + 1] = result.message end
    return show_message(err, result, ctx, config)
end
vim.notify = function(message, level, ...)
    if level == vim.log.levels.ERROR then errors[#errors + 1] = message end
    if level == vim.log.levels.WARN then warnings[#warnings + 1] = message end
    return notify(message, level, ...)
end

local function write(path, lines)
    vim.fn.mkdir(vim.fs.dirname(path), 'p')
    assert(vim.fn.writefile(lines, path) == 0)
    return path
end

local function open(path)
    vim.cmd('stopinsert')
    vim.cmd('edit ' .. vim.fn.fnameescape(path))
    return vim.api.nvim_get_current_buf()
end

local function client_for(buf, name)
    local client
    assert(vim.wait(45000, function()
        client = vim.lsp.get_clients({ bufnr = buf, name = name })[1]
        return client and client.initialized
    end, 50), name .. ' did not attach; enabled=' .. tostring(vim.lsp.is_enabled(name)) .. '; events=' .. vim.inspect(trace))
    assert(#vim.lsp.get_clients({ bufnr = buf }) == 1, 'multiple language servers attached')
    return client
end

local function completion(client, buf, line, character, expected, timeout)
    local found = false
    assert(vim.wait(timeout or 20000, function()
        local response = client:request_sync('textDocument/completion', {
            textDocument = { uri = vim.uri_from_bufnr(buf) },
            position = { line = line, character = character },
            context = { triggerKind = 1 },
        }, 3000, buf)
        local result = response and response.result
        for _, item in ipairs(result and (result.items or result) or {}) do
            if item.label:find(expected, 1, true) then found = true end
        end
        return found
    end, 200), 'missing API completion: ' .. expected)
end

local function run_and_wait(path, expected)
    open(path)
    output = ''
    require('compile').run()
    assert(vim.wait(15000, function() return output:find(expected, 1, true) ~= nil end, 50), output)
    assert(vim.wait(5000, function() return require('compile').job == nil end), 'run did not finish')
    vim.cmd('stopinsert')
    vim.cmd('wincmd p')
end

local function check()
    assert(vim.wait(10000, function() return vim.fn.exists(':UpdateTools') == 2 end))
    local plain = write(fixture .. '/plain/main.lua', { 'print("PLAIN_OK")', 'love.graphics.print("unknown")', 'vim.api.nvim_get_current_buf()' })
    local love = write(fixture .. '/love/src/main.lua', { 'function love.load()', '  print("LOVE_OK")', '  love.event.quit()', 'end', 'function love.draw() love.graphics.print("ok") end' })
    write(fixture .. '/love/src/conf.lua', { 'function love.conf(t)', '  t.window = false', '  t.modules.audio = false', 'end' })
    write(fixture .. '/love/.luarc.jsonc', { '{', '  // LÖVE settings; no machine paths', '  "runtime.version": "LuaJIT",', '  "runtime.special": { "love.filesystem.load": "loadfile", /* trailing comment */ },', '}' })
    local roblox = write(fixture .. '/roblox/src/init.lua', { 'local part = Instance.new("Part")', 'part.Anchored = true', 'local n: number = 1', 'print(n)', 'local child = require(script.module)', 'print(child.value)', 'local checked: number = child.value', 'print(checked)' })
    local new_module = write(fixture .. '/roblox/src/module.luau', { 'return { value = 1 }' })
    write(fixture .. '/roblox/default.project.json', { '{"name":"Check","tree":{"$className":"DataModel","ReplicatedStorage":{"$className":"ReplicatedStorage","Shared":{"$path":"src"}}}}' })
    write(fixture .. '/roblox/.luaurc', { '{"languageMode":"strict"}' })
    write(fixture .. '/roblox/.config.luau', {
        'return { luau = { aliases = { Shared = "@game/ReplicatedStorage/Shared" } } }',
    })
    write(fixture .. '/roblox/.gitignore', { '/build/' })
    vim.fn.writefile({ 'print(require "@Shared/module")' }, roblox, 'a')
    write(fixture .. '/roblox/rokit.toml', { '[tools]', 'rojo = "rojo-rbx/rojo@7.7.1"' })
    local standard = write(fixture .. '/luau/main.luau', { 'local value: number = 1', 'print(value)' })
    write(fixture .. '/luau/.luaurc', { '{"languageMode":"nonstrict"}' })
    local helper = write(fixture .. '/roblox/tools/helper.lua', { 'return math.abs(-1)' })
    write(fixture .. '/roblox/tools/.luarc.json', { '{}' })
    assert(project.detect(plain).kind == 'lua')
    assert(project.detect(love).kind == 'love')
    assert(project.detect(love).root == vim.fs.normalize(fixture .. '/love'), 'workspace must include src/')
    assert(project.detect(roblox).kind == 'roblox' and project.filetype(roblox) == 'luau')
    assert(project.filetype(new_module) == 'luau')
    assert(project.detect(helper).kind == 'lua' and project.filetype(helper) == 'lua')
    assert(project.detect(standard).kind == 'luau')
    assert(project.detect(vim.fn.stdpath('config') .. '/init.lua').kind == 'nvim')
    print('PASS: project detection, JSONC, nested Lua tools and mixed extensions')

    local plain_buf = open(plain)
    local plain_client = client_for(plain_buf, 'lua_ls')
    assert(not package.loaded['luau-lsp'], 'ordinary Lua loaded Roblox definition components')
    assert(not (plain_client.config.settings.Lua.diagnostics or {}).globals)
    assert(not plain_client.config.settings.Lua.workspace.library)
    assert(vim.wait(20000, function()
        local globals = {}
        for _, diagnostic in ipairs(vim.diagnostic.get(plain_buf)) do
            if diagnostic.code == 'undefined-global' then globals[diagnostic.message] = true end
        end
        local text = vim.inspect(globals)
        return text:find('love', 1, true) and text:find('vim', 1, true)
    end, 100), 'ordinary Lua must diagnose foreign globals')

    local love_buf = open(love)
    local love_client = client_for(love_buf, 'lua_ls')
    assert(love_client.config.settings.Lua.runtime.version == 'LuaJIT')
    completion(love_client, love_buf, 4, 35, 'print')
    local helper_buf = open(helper)
    client_for(helper_buf, 'lua_ls')
    local standard_buf = open(standard)
    local standard_client = client_for(standard_buf, 'luau_standard')
    assert(standard_client.config.init_options.fflags.LuauSolverV2 == 'true')
    assert(standard_client:supports_method('textDocument/diagnostic'), 'standalone Luau must use pull diagnostics')
    assert(not standard_client:supports_method('workspace/diagnostic'), 'disabled workspace diagnostics must not create hidden buffers')
    print('PASS: real LuaLS diagnostics, LÖVE API completion and standalone Luau isolation')

    local on_exit = vim.lsp.config['luau-lsp'].on_exit
    vim.lsp.config('luau-lsp', {
        settings = { ['luau-lsp'] = { diagnostics = { strictDatamodelTypes = true } } },
        on_exit = function(code, signal, id)
            exit_codes[id] = code
            on_exit(code, signal, id)
        end,
    })
    -- Model a cold/slow Rokit launch and a partially written first sourcemap.
    local rojo_starts, owned_job = 0, nil
    local function delayed_rojo(command, options, on_exit)
        local is_rojo = command[1] == 'rojo'
        if command[1] == 'rojo' then
            rojo_starts = rojo_starts + 1
            local wrapper = write(fixture .. '/delayed-rojo.lua', vim.split('vim.wait(2000)\nlocal result = vim.system('
                .. vim.inspect(command) .. ', { stdout = false, stderr = function(_, data) if data then io.stderr:write(data) end end }):wait()\nos.exit(result.code)', '\n'))
            command = { vim.v.progpath, '--clean', '-l', wrapper }
        end
        local job = system(command, options, on_exit)
        if is_rojo then owned_job = job end
        return job
    end
    vim.system = delayed_rojo
    local roblox_buf = open(roblox)
    assert(vim.bo[roblox_buf].filetype == 'luau', 'Roblox .lua filetype is ' .. vim.bo[roblox_buf].filetype)
    local detected_root
    vim.lsp.config['luau-lsp'].root_dir(roblox_buf, function(root) detected_root = root end)
    assert(detected_root == project.detect(roblox).root, 'LSP root callback failed')
    local roblox_client = client_for(roblox_buf, 'luau-lsp')
    assert(vim.tbl_contains(roblox_client.settings['luau-lsp'].ignoreGlobs, 'build/**'))
    assert(type(roblox_client.capabilities.textDocument.diagnostic) == 'table', 'plugin disabled pull diagnostic capabilities')
    assert(roblox_client:supports_method('textDocument/diagnostic'), 'plugin removed the server diagnostic provider')
    assert(not roblox_client:supports_method('workspace/diagnostic'), 'Roblox must not pull disabled workspace diagnostics')
    vim.system = system
    assert(rojo_starts == 1, 'expected one delayed sourcemap process')
    assert(roblox_client.config.init_options.fflags.LuauSolverV2 == 'true')
    assert(not roblox_client.settings['luau-lsp'].sourcemap.enabled, 'sourcemap enabled before first output')
    local map_path = roblox_client.config.settings['luau-lsp'].sourcemap.sourcemapFile
    write(map_path, { '{' })
    vim.wait(250, function() return false end)
    assert(not roblox_client.settings['luau-lsp'].sourcemap.enabled, 'partially written sourcemap was enabled')
    completion(roblox_client, roblox_buf, 0, 22, 'new')
    assert(map_path:find(vim.fs.normalize(vim.fn.stdpath('cache')), 1, true) == 1)
    assert(vim.wait(15000, function() return roblox_client.settings['luau-lsp'].sourcemap.enabled end),
        'Rojo sourcemap was not enabled after valid output')
    local map = vim.json.decode(table.concat(vim.fn.readfile(map_path), '\n'))
    assert(map.className == 'DataModel')
    completion(roblox_client, roblox_buf, 4, #('local child = require(script.'), 'module')
    completion(roblox_client, roblox_buf, 5, #('print(child.'), 'value')
    local definition = roblox_client:request_sync('textDocument/definition', {
        textDocument = { uri = vim.uri_from_bufnr(roblox_buf) }, position = { line = 8, character = 23 },
    }, 5000, roblox_buf)
    local target = assert(definition and definition.result and definition.result[1], 'alias definition missing')
    assert(vim.uv.fs_realpath(vim.uri_to_fname(target.uri)) == vim.uv.fs_realpath(new_module), 'alias points to ' .. target.uri)
    write(fixture .. '/roblox/src/extra.luau', { 'return {}' })
    assert(vim.wait(5000, function()
        return table.concat(vim.fn.readfile(map_path), '\n'):find('extra', 1, true) ~= nil
    end), 'sourcemap watcher did not update after creating a module')
    completion(roblox_client, roblox_buf, 4, #('local child = require(script.'), 'extra', 5000)
    -- Establish the dependency's inferred type before testing invalidation.
    local child_type = roblox_client:request_sync('textDocument/hover', {
        textDocument = { uri = vim.uri_from_bufnr(roblox_buf) }, position = { line = 5, character = 15 },
    }, 5000, roblox_buf)
    assert(child_type and child_type.result and child_type.result.contents.value:find('number', 1, true),
        'module value type did not resolve before dependency changes')
    local newer_buf = open(new_module)
    assert(client_for(newer_buf, 'luau-lsp').id == roblox_client.id, 'same project should reuse one client')
    assert(vim.wait(5000, function() return diagnosed[newer_buf] end, 20), 'initial module diagnostics did not arrive')
    local function has_type_error()
        for _, diagnostic in ipairs(vim.diagnostic.get(roblox_buf)) do
            if diagnostic.severity == vim.diagnostic.severity.ERROR then return true end
        end
        return false
    end
    vim.api.nvim_buf_set_lines(newer_buf, 0, -1, false, { 'return { value = "wrong" }' })
    vim.cmd.write()
    assert(vim.wait(5000, has_type_error, 20), 'saving a dependency did not refresh the open consumer diagnostics')
    vim.api.nvim_buf_set_lines(newer_buf, 0, -1, false, { 'return { value = 1 }' })
    open(roblox)
    assert(vim.wait(5000, function() return not has_type_error() end, 20),
        'entering the consumer did not clear a stale dependency diagnostic')
    print('PASS: Luau pull diagnostics refresh dependencies on save and buffer entry')
    assert(workspace_requests == 0, 'Luau configuration refresh requested whole-workspace diagnostics')
    local proc_count = #vim.lsp.get_clients({ name = 'luau-lsp' })
    assert(proc_count == 1)
    vim.api.nvim_buf_delete(roblox_buf, { force = true })
    vim.api.nvim_buf_delete(newer_buf, { force = true })
    assert(vim.wait(5000, function() return roblox_client:is_stopped() and vim.fn.filereadable(map_path) == 0 end), 'project did not release LSP/sourcemap')
    assert(exit_codes[roblox_client.id] == 0, 'Roblox LSP did not shut down cleanly: ' .. tostring(exit_codes[roblox_client.id]))
    assert(vim.fn.filereadable(fixture .. '/roblox/sourcemap.json') == 0)
    print('PASS: delayed/partial sourcemap startup, live new-module completion, reuse and cleanup')

    local early = write(fixture .. '/early-close/src/init.luau', { 'local value = Instance.new("Part")' })
    write(fixture .. '/early-close/default.project.json', { '{"name":"Early","tree":{"$className":"DataModel","ReplicatedStorage":{"$path":"src"}}}' })
    write(fixture .. '/early-close/rokit.toml', { '[tools]', 'rojo = "rojo-rbx/rojo@7.7.1"' })
    vim.system = delayed_rojo
    local early_buf = open(early)
    local early_client = client_for(early_buf, 'luau-lsp')
    vim.system = system
    local early_job = owned_job
    local early_map = early_client.settings['luau-lsp'].sourcemap.sourcemapFile
    assert(not early_client.settings['luau-lsp'].sourcemap.enabled)
    -- Confirm workspace initialization has completed while the map is still pending.
    completion(early_client, early_buf, 0, #('local value = Instance.'), 'new')
    assert(not early_client.settings['luau-lsp'].sourcemap.enabled)
    vim.api.nvim_buf_delete(early_buf, { force = true })
    assert(vim.wait(5000, function()
        return early_client:is_stopped() and early_job:is_closing() and vim.fn.filereadable(early_map) == 0
    end), 'closing during generation retained a job or sourcemap')

    local failure_script = write(fixture .. '/failed-rojo.lua', { 'io.stderr:write("SIMULATED_ROJO_FAILURE\\n")', 'os.exit(7)' })
    vim.system = function(command, options, on_exit)
        if command[1] == 'rojo' then command = { vim.v.progpath, '--clean', '-l', failure_script } end
        return system(command, options, on_exit)
    end
    local failed_buf = open(early)
    local failed_client = client_for(failed_buf, 'luau-lsp')
    vim.system = system
    assert(vim.wait(5000, function()
        return table.concat(warnings, '\n'):find('SIMULATED_ROJO_FAILURE', 1, true) ~= nil
    end), 'Rojo failure was not reported')
    assert(not failed_client.settings['luau-lsp'].sourcemap.enabled)
    completion(failed_client, failed_buf, 0, #('local value = Instance.'), 'new')
    vim.api.nvim_buf_delete(failed_buf, { force = true })
    print('PASS: generation cancellation and failure preserve Roblox APIs without loading missing maps')

    local nvim_buf = open(vim.fn.stdpath('config') .. '/lua/project.lua')
    local nvim_client = client_for(nvim_buf, 'lua_ls')
    assert(nvim_client.config.settings.Lua.diagnostics.globals[1] == 'vim')
    for index, line in ipairs(vim.api.nvim_buf_get_lines(nvim_buf, 0, -1, false)) do
        local _, last = line:find('vim.api.', 1, true)
        if last then completion(nvim_client, nvim_buf, index - 1, last + #('nvim_buf_'), 'nvim_buf_get_name', 45000); break end
    end
    vim.api.nvim_buf_delete(nvim_buf, { force = true })
    print('PASS: real Neovim API completion stays in the Neovim environment')

    local init_file = write(fixture .. '/init-project/main.lua', { 'print("init")' })
    vim.cmd('cd ' .. vim.fn.fnameescape(fixture .. '/init-project'))
    open(init_file)
    project.init('love')
    assert(project.detect(init_file).kind == 'love')
    assert(vim.wait(1000, function() return vim.b.bread_project_kind == 'love' end))
    local config_path = fixture .. '/init-project/.luarc.json'
    local before = table.concat(vim.fn.readfile(config_path), '\n')
    assert(not pcall(project.init, 'lua'), 'existing config must not be overwritten')
    assert(table.concat(vim.fn.readfile(config_path), '\n') == before)
    vim.cmd('LuaProjectUse lua')
    assert(project.detect(init_file).kind == 'lua')
    vim.cmd('LuaProjectUse auto')
    assert(project.detect(init_file).kind == 'love')
    print('PASS: explicit initialization, no overwrite and session override')

    local inferred = write(fixture .. '/inferred/main.lua', { 'print("plain")' })
    vim.fn.mkdir(fixture .. '/inferred/.git', 'p')
    local inferred_buf = open(inferred)
    local initial_client = client_for(inferred_buf, 'lua_ls')
    local detect, detections = project.detect, 0
    project.detect = function(...)
        detections = detections + 1
        return detect(...)
    end
    for _ = 1, 20 do
        vim.api.nvim_exec_autocmds('BufEnter', { group = 'BreadProjectLabel', buffer = inferred_buf })
    end
    project.detect = detect
    assert(detections == 0, 'switching cached buffers rescanned the project')
    vim.api.nvim_buf_set_lines(inferred_buf, 0, -1, false, { 'function love.load()', 'end', 'love.graphics.print("hi")' })
    vim.cmd.write()
    assert(vim.wait(10000, function()
        local current = vim.lsp.get_clients({ bufnr = inferred_buf, name = 'lua_ls' })[1]
        return current and current.initialized and current.id ~= initial_client.id
    end), 'LÖVE inference did not restart LuaLS')
    local inferred_client = client_for(inferred_buf, 'lua_ls')
    assert(vim.b[inferred_buf].bread_project_kind == 'love')
    assert(inferred_client.config.settings.Lua.workspace.library[1]:find('love2d', 1, true))
    completion(inferred_client, inferred_buf, 2, #('love.graphics.'), 'print')
    vim.api.nvim_buf_set_lines(inferred_buf, 0, -1, false, { 'print("plain again")' })
    vim.cmd.write()
    assert(vim.wait(10000, function()
        local current = vim.lsp.get_clients({ bufnr = inferred_buf, name = 'lua_ls' })[1]
        return current and current.initialized and current.id ~= inferred_client.id
    end), 'removing LÖVE callbacks did not refresh LuaLS')
    assert(not client_for(inferred_buf, 'lua_ls').config.settings.Lua.workspace.library)
    assert(project.search_root() == project.detect(inferred).root, 'search used a nested file directory')
    vim.api.nvim_buf_set_lines(inferred_buf, 0, -1, false, { 'local value={x=1}', 'print(value.x)' })
    vim.fn.maparg(',cf', 'n', false, true).callback()
    assert(vim.wait(10000, function()
        return vim.api.nvim_buf_get_lines(inferred_buf, 0, 1, false)[1]:find('local value = ', 1, true) ~= nil
    end), 'manual LSP format did not format the buffer')
    vim.api.nvim_win_set_cursor(0, { 1, 0 })
    vim.cmd.normal('gcc')
    assert(vim.api.nvim_buf_get_lines(inferred_buf, 0, 1, false)[1]:match('^%-%-'), 'native commenting failed')
    vim.cmd.normal('gcc')
    vim.api.nvim_buf_delete(inferred_buf, { force = true })
    assert(not vim.api.nvim_buf_is_valid(inferred_buf) or not vim.b[inferred_buf].bread_project_cache,
        'deleted buffer retained project cache')
    print('PASS: cached switching, live LÖVE inference, project search root, formatting and native comments')

    -- Capture real jobs with pipes; headless Windows ConPTY bypasses buffers.
    vim.fn.jobstart = function(command, options)
        options.term = nil
        options.stdout_buffered, options.stderr_buffered = true, true
        options.on_stdout = function(_, lines) output = output .. table.concat(lines, '\n') end
        options.on_stderr = function(_, lines) output = output .. table.concat(lines, '\n') end
        return jobstart(command, options)
    end
    local runnable = write(fixture .. '/plain/run.lua', { 'print("PLAIN_OK")' })
    run_and_wait(runnable, 'PLAIN_OK')
    assert(vim.fn.isdirectory(fixture .. '/plain/__debug__') == 0)
    assert(vim.fn.filereadable(fixture .. '/plain/.luarc.json') == 0, 'opening/running plain Lua must not create config')
    run_and_wait(love, 'LOVE_OK')
    assert(vim.fn.isdirectory(fixture .. '/love/src/__debug__') == 0)
    local long_file = write(fixture .. '/plain/long.lua', { 'print("RUNNING")', 'while true do vim.wait(1000) end' })
    open(long_file)
    require('compile').run()
    local old_job = require('compile').job
    vim.cmd('stopinsert')
    vim.cmd('wincmd p')
    require('compile').run()
    assert(vim.wait(5000, function() return vim.fn.jobwait({ old_job }, 0)[1] ~= -1 end), 'restart left old process running')
    local current_job = require('compile').job
    require('compile').stop()
    assert(vim.wait(5000, function() return vim.fn.jobwait({ current_job }, 0)[1] ~= -1 end), 'stop left process running')
    print('PASS: real Lua/LÖVE runners, nested entry, restart and stop without debug artifacts')
    assert(#errors == 0, table.concat(errors, '\n'))
    assert(vim.v.errmsg == '', vim.v.errmsg)
end

-- Let VimEnter finish: asynchronously enabled servers attach existing buffers
-- after startup, just as they do in an interactive editing session.
vim.defer_fn(function()
    local ok, err = xpcall(check, debug.traceback)
    vim.fn.jobstart = jobstart
    vim.system = system
    vim.lsp.handlers['window/showMessage'] = show_message
    if package.loaded.compile then require('compile').stop() end
    if not ok then
        vim.api.nvim_err_writeln(err)
        vim.cmd('cquit 1')
    else
        print('PASS: all project development checks')
        vim.cmd('qa!')
    end
end, 100)
