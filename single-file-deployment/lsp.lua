-- +-----------------------------------------------+
-- |                                               |
-- |            LANGUAGE SERVER CONFIG             |
-- |                                               |
-- +-----------------------------------------------+


-- timeouts used here, in milliseconds
local LSP_DELAY = {
    updatetime_ms = 1000,       -- idle time before CursorHold fires
    restart_ms = 300,           -- wait after restart before re-firing FileType
    detach_check_ms = 100,      -- wait after LspDetach to confirm clients are gone
    context_debounce_ms = 250,  -- handle only the last documentSymbol within 250ms
}

-- one tag per tab page: set on VimEnter/TabNew; otherwise use the current tab page id
local function tab_tag()
    return vim.t.lsp_extension_tabpage_tag or tostring(vim.api.nvim_get_current_tabpage())
end

local servers = {
    --[[
    ccls = {
        cmd = { 'ccls' },
        filetypes = {
            'c',
            'cpp',
            'objc',
            'objcpp',
            'cuda'
        },
        root_markers = {
            'compile_commands.json',
            '.ccls',
            '.git'
        },
        offset_encoding = 'utf-32',
        -- ccls rejects an empty root directory
        single_file_support = false,
    },
    jedi = {
        cmd = { 'jedi-language-server' },
        filetypes = { 'python' },
        root_markers = {
            'pyproject.toml',
            'setup.py',
            'setup.cfg',
            'requirements.txt',
            'Pipfile',
            '.git',
        },
        single_file_support = true,
    },
    --]]
    vim_ls = {
        cmd = { 'vim-language-server', '--stdio' },
        filetypes = { 'vim' },
        root_markers = { '.git' },
        single_file_support = true,
        init_options = {
            isNeovim = true,
            iskeyword = '@,48-57,_,192-255,-#',
            vimruntime = '',
            runtimepath = '',
            diagnostic = { enable = true },
            indexes = {
                runtimepath = true,
                gap = 100,
                count = 3,
                projectRootPatterns = { 'runtime', 'nvim', '.git', 'autoload', 'plugin' },
            },
            suggest = { fromVimruntime = true, fromRuntimepath = true },
        },
    },
    basedpyright = {
        cmd = { 'basedpyright-langserver', '--stdio' },
        filetypes = { 'python' },
        root_markers = {
            'pyproject.toml',
            'setup.py',
            'setup.cfg',
            'requirements.txt',
            'Pipfile',
            'pyrightconfig.json',
            '.git',
        },
        single_file_support = true,
        settings = {
            basedpyright = {
                analysis = {
                    autoSearchPaths = true,
                    useLibraryCodeForTypes = true,
                    diagnosticMode = 'openFilesOnly',
                },
            },
        },
    },
    --[[
    pylsp = {
        cmd = { 'pylsp' },
        filetypes = { 'python' },
        root_markers = {
            'pyproject.toml',
            'setup.py',
            'setup.cfg',
            'requirements.txt',
            'Pipfile',            
            '.git',
        },
        single_file_support = true,
        settings = {
            pylsp = {
                plugins = {
                    pycodestyle = {
                        ignore = {'W391'},
                        maxLineLength = 100
                    }
                }
            }              
        },
    },
    --]]
    clangd = {
        cmd = { 'clangd' },
        filetypes = {
            'c',
            'cpp',
            'objc',
            'objcpp',
            'cuda',
            'proto'
        },
        root_markers = {
            '.clangd',
            '.clang-tidy',
            '.clang-format',
            'compile_commands.json',
            'compile_flags.txt',
            'configure.ac', -- autotools build marker
            '.git'
        },
        single_file_support = true,
        capabilities = {
            textDocument = {
                completion = {
                    editsNearCursor = true,
                },
            },
          offsetEncoding = { 'utf-16' },
        },
    },
    lua_ls = {
        cmd = { 'lua-language-server' },
        root_markers = {
            '.luarc.json',
            '.luarc.jsonc',
            '.luacheckrc',
            '.stylua.toml',
            'stylua.toml',
            'selene.toml',
            'selene.yml',
            '.git'
        },
        filetypes = { 'lua' },
        single_file_support = true,
    },
    gopls = {
        cmd = { 'gopls' },
        root_markers = {
            'go.work',
            'go.mod',
            '.git'
        },
        filetypes = {
            'go',
            'gomod',
            'gowork',
            'gotmpl'
        },
    },
}

-- +-----------------------------------------------+
-- |                                               |
-- |           LSP KEYS AND BUFFER SETUP           |
-- |                                               |
-- +-----------------------------------------------+

-- restart the LSP servers for the current buffer (does not save the file)
local function restart_cur_buf_language_servers()
    local bufnr = vim.api.nvim_get_current_buf()
    local ft = vim.bo[bufnr].filetype
    -- delay the restart one tick so stopping inside a mapping or command does not block the UI
    vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(bufnr) then
            return
        end
        for _, client in ipairs(vim.lsp.get_clients({ bufnr = bufnr })) do
            client:stop(true)
        end
        vim.b[bufnr].lsp_buf_setup = nil
        vim.defer_fn(function()
            if vim.api.nvim_buf_is_valid(bufnr) then
                vim.api.nvim_buf_call(bufnr, function()
                    vim.cmd('doautocmd FileType ' .. ft)
                end)
            end
        end, LSP_DELAY.restart_ms)
    end)
end

vim.api.nvim_create_user_command('LspRestartBuf', restart_cur_buf_language_servers, {})

-- g prefix: after g wait for the next key; if it matches, run it, else pass count+g<key> to native
local G_PREFIX = {
    e = function() vim.diagnostic.open_float({ border = 'rounded' }) end,  -- e: diagnostics float
    h = function() vim.lsp.buf.hover({ border = 'rounded' }) end,  -- h: hover docs
    s = function() vim.lsp.buf.signature_help({ border = 'rounded' }) end,  -- s: signature help
    a = vim.diagnostic.setloclist,  -- a: diagnostics list
    D = vim.lsp.buf.declaration,  -- D: declaration
    d = vim.lsp.buf.definition,  -- d: definition
    i = vim.lsp.buf.implementation,  -- i: implementation
    r = vim.lsp.buf.references,  -- r: references
    t = vim.lsp.buf.type_definition,  -- t: type definition
    R = vim.lsp.buf.rename,  -- R: rename
    u = restart_cur_buf_language_servers,  -- u: restart server
}

local function g_mode()
    local count = vim.v.count
    vim.api.nvim_echo({ { 'Waiting for next key after g ... ' } }, false, {})
    local ok, key = pcall(vim.fn.getcharstr)
    vim.cmd('redraw')
    if not ok or key == '' or key == '\27' or key == '\3' then
        return
    end
    local action = G_PREFIX[key]
    if action then
        action()
    else
        local seq = (count > 0 and tostring(count) or '') .. 'g' .. key
        vim.api.nvim_feedkeys(seq, 'n', false)
    end
end

-- LSP completion: use Neovim's built-in engine (it applies imports, snippets,
-- resolves details, etc.) and only decide WHEN to trigger it.
-- Once the menu is open Vim filters it locally, so extra keystrokes send no requests.
local complete_seq = 0

-- word before the cursor, plus the 1-based column where it starts
local function current_prefix()
    local line = vim.api.nvim_get_current_line()
    local col = vim.api.nvim_win_get_cursor(0)[2]
    local word = line:sub(1, col):match('[%w_]*$') or ''
    return word, col - #word + 1
end

function _G.NvimConfCompleteAuto()
    if vim.fn.pumvisible() == 1 then
        return
    end
    local bufnr = vim.api.nvim_get_current_buf()
    complete_seq = complete_seq + 1
    local seq = complete_seq
    vim.defer_fn(function()
        if seq ~= complete_seq then
            return
        end
        if vim.api.nvim_get_current_buf() ~= bufnr or vim.fn.mode():sub(1, 1) ~= 'i' then
            return
        end
        if vim.fn.pumvisible() == 1 then
            return
        end
        local prefix, start_col = current_prefix()
        if #prefix == 0 then
            -- empty prefix: only pop after a member-access character
            local before = vim.api.nvim_get_current_line():sub(start_col - 1, start_col - 1)
            if before ~= '.' and before ~= ':' and before ~= '>' then
                return
            end
        end
        pcall(vim.lsp.completion.get)
    end, 60)
end

-- install the keys once per buffer that has an LSP client
local function setup_buffer_keymaps(bufnr)
    if vim.b[bufnr].lsp_buf_setup then
        return
    end
    vim.b[bufnr].lsp_buf_setup = true
    local opt = { buffer = bufnr, noremap = true, silent = true }
    vim.keymap.set('n', 'g', g_mode, opt)
    vim.keymap.set('n', '<C-j>', function() vim.diagnostic.jump({ count = 1, float = false }) end, opt)
    vim.keymap.set('n', '<C-k>', function() vim.diagnostic.jump({ count = -1, float = false }) end, opt)
    vim.bo[bufnr].omnifunc = ''
    vim.o.updatetime = LSP_DELAY.updatetime_ms
    vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
        buffer = bufnr,
        callback = function() vim.lsp.buf.document_highlight() end,
    })
    vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
        buffer = bufnr,
        callback = function() vim.lsp.buf.clear_references() end,
    })
end

local function on_attach(client, bufnr)
    setup_buffer_keymaps(bufnr)
    pcall(vim.lsp.completion.enable, true, client.id, bufnr, { autotrigger = false })
end

-- clear keys and omnifunc after LSP detach so leftover mappings do not error "not supported by any server"
vim.api.nvim_create_autocmd('LspDetach', {
    group = vim.api.nvim_create_augroup('UserLspDetach', { clear = true }),
    callback = function(args)
        local bufnr = args.buf
        -- wait a bit before checking: during stop the client still shows in get_clients() briefly
        vim.defer_fn(function()
            if not vim.api.nvim_buf_is_valid(bufnr) then
                return
            end
            if #vim.lsp.get_clients({ bufnr = bufnr }) > 0 then
                return
            end
            vim.b[bufnr].lsp_buf_setup = nil
            for _, lhs in ipairs({ 'g', '<C-j>', '<C-k>' }) do
                pcall(vim.keymap.del, 'n', lhs, { buffer = bufnr })
            end
            local ofu = vim.bo[bufnr].omnifunc
            if ofu ~= '' and (ofu:find('lsp') or ofu:sub(1, 4) == '<Lua') then
                vim.bo[bufnr].omnifunc = ''
            end
        end, LSP_DELAY.detach_check_ms)
    end,
})

-- install the keys again on BufEnter so they still work after LSP reconnects
vim.api.nvim_create_autocmd('BufEnter', {
    group = vim.api.nvim_create_augroup('UserLspBufEnter', { clear = true }),
    callback = function(args)
        if next(vim.lsp.get_clients({ bufnr = args.buf })) ~= nil then
            setup_buffer_keymaps(args.buf)
        end
    end,
})

-- register all servers with vim.lsp.config / vim.lsp.enable (0.11+)
for name, conf in pairs(servers) do
    conf.on_attach = on_attach
    vim.lsp.config(name, conf)
    if vim.fn.executable(conf.cmd[1]) == 1 then
        vim.lsp.enable(name)
    end
end


local SK = vim.lsp.protocol.SymbolKind

-- the standard LSP SymbolKind only defines 1..26; these are non-standard values:
--   27/28 are Component/Fragment, extended by some clients
--   252..255 are ccls private kinds (TypeAlias/Parameter/StaticMethod/Macro)
local EXT_KIND = {
    Component = 27,
    Fragment = 28,
    TypeAlias = 252,
    Parameter = 253,
    StaticMethod = 254,
    Macro = 255,
}
-- display info per SymbolKind: { abbr, icon, group suffix, link }
local KIND = {
    [SK.File] = { 'Fl', ' F ', 'File' , 'Identifier' },
    [SK.Module] = { 'Mod', ' M ', 'Module' , 'Include' },
    [SK.Namespace] = { 'Ns', ' N ', 'Namespace' , 'Include' },
    [SK.Package] = { 'Pkg', ' P ', 'Package' , 'Include' },
    [SK.Class] = { 'Cls', ' C ', 'Class' , 'Type' },
    [SK.Method] = { 'Mth', ' M ', 'Method' , 'Function' },
    [SK.Property] = { 'Prop', ' P ', 'Property' , 'Identifier' },
    [SK.Field] = { 'Fld', ' F ', 'Field' , 'Identifier' },
    [SK.Constructor] = { 'Ctor', ' C ', 'Constructor' , 'Special' },
    [SK.Enum] = { 'Enum', ' E ', 'Enum' , 'Type' },
    [SK.Interface] = { 'If', ' I ', 'Interface' , 'Type' },
    [SK.Function] = { 'Fn', ' F ', 'Function' , 'Function' },
    [SK.Variable] = { 'Var', ' V ', 'Variable' , 'Constant' },
    [SK.Constant] = { 'Const', ' C ', 'Constant' , 'Constant' },
    [SK.String] = { 'Str', ' S ', 'String' , 'String' },
    [SK.Number] = { 'Num', ' N ', 'Number' , 'Number' },
    [SK.Boolean] = { 'Bool', ' B ', 'Boolean' , 'Boolean' },
    [SK.Array] = { 'Arr', ' A ', 'Array' , 'Constant' },
    [SK.Object] = { 'Obj', ' O ', 'Object' , 'Type' },
    [SK.Key] = { 'Key', ' K ', 'Key' , 'Type' },
    [SK.Null] = { 'Null', ' N ', 'Null' , 'Type' },
    [SK.EnumMember] = { 'EnumM', ' E ', 'EnumMember' , 'Identifier' },
    [SK.Struct] = { 'St', ' S ', 'Struct' , 'Structure' },
    [SK.Event] = { 'Evt', ' E ', 'Event' , 'Type' },
    [SK.Operator] = { 'Op', ' O ', 'Operator' , 'Identifier' },
    [SK.TypeParameter] = { 'TP', ' T ', 'TypeParameter' , 'Identifier' },
    [EXT_KIND.Component] = { 'Comp', ' C ', 'Component' , 'Function' },
    [EXT_KIND.Fragment] = { 'Frag', ' F ', 'Fragment' , 'Constant' },
    [EXT_KIND.TypeAlias] = { 'TA', ' T ', 'TypeAlias' , 'Type' },
    [EXT_KIND.Parameter] = { 'Param', ' P ', 'Parameter' , 'Identifier' },
    [EXT_KIND.StaticMethod] = { 'SM', ' S ', 'StaticMethod' , 'Function' },
    [EXT_KIND.Macro] = { 'Mac', ' M ', 'Macro' , 'Function' },
}

-- derived from KIND (keep the old variable names so outside references still work)
local kind_names, icons, icon_colors = {}, {}, {}
for k, v in pairs(KIND) do
    kind_names[k] = v[1]
    icons[k] = v[2]
    icon_colors[k] = 'SymbolIcon_' .. v[3]
end


-- characters used for indent guides
local markers = {
    " └─",
    " ├─",
    " │ ",
    "   ",
}

-- highlight groups
-- outline/symbol icon highlights: all declared with nvim_set_hl (Constructor used to link to a missing group; fixed)
-- icon highlights are generated from KIND; only non-kind UI groups are listed here
for _, v in pairs(KIND) do
    vim.api.nvim_set_hl(0, 'SymbolIcon_' .. v[3], { link = v[4] })
end

local ui_highlights = {
    FocusedSymbol = 'CursorLine',
    SymbolIndent = 'Comment',
    SymbolName = 'Normal',
    SymbolDetail = 'Directory',
    SymbolKindName = 'Comment',
}
for group, target in pairs(ui_highlights) do
    vim.api.nvim_set_hl(0, group, { link = target })
end


local lsp_extension_tabpage_tag_augroup = vim.api.nvim_create_augroup("LspExtensionTabpageTag", { clear = true })
vim.api.nvim_create_autocmd({ "TabNew" , "VimEnter" }, {
    group = lsp_extension_tabpage_tag_augroup,
    callback = function ()
        vim.t.lsp_extension_tabpage_tag = vim.fn.win_getid()
    end
})


-- +-----------------------------------------------+
-- |                                               |
-- |       SYMBOL OUTLINE: NESTED AND SORTED       |
-- |                                               |
-- +-----------------------------------------------+


-- ask for documentSymbol and take the first client that returns a result
local function request_document_symbol(bufnr, on_result)
    vim.lsp.buf_request_all(
        bufnr,
        'textDocument/documentSymbol',
        { textDocument = vim.lsp.util.make_text_document_params() },
        function(results)
            for _, r in pairs(results or {}) do
                if r.result ~= nil then
                    on_result(r.result)
                    return
                end
            end
            on_result(nil)
        end
    )
end

local SymbolOutline = {}

-- metatable inheritance: new() returns a new table so state is not shared across windows or tabs
local SymbolOutlineSorted = setmetatable({}, { __index = SymbolOutline })

local SymbolOutlineNested = setmetatable({}, { __index = SymbolOutline })

function SymbolOutline:new()
    local self = setmetatable({}, { __index = SymbolOutline })
    self.symbol_infos = {}
    self.source_open_row = -1
    self.presentings = {}
    self.presentings_item_lens = {}
    self.outline_type = ""
    self.presentings_line_kinds = {}
    self.jump_positions = {}
    self.is_refresh = false
    self.refresh_outline_win = -1
    self.refresh_outline_buf = -1
    return self
end

-- find a window by buffer name in the current tab page
function SymbolOutline:get_win_buf_by(buf_name)
    if type(buf_name) ~= 'string' then
        return -1, -1
    end
    local buf = vim.fn.bufnr(buf_name)
    if buf == -1 then
        return -1, -1
    end
    local tabpage_list_wins = vim.api.nvim_tabpage_list_wins(0)
    for i = 1, #tabpage_list_wins do
        local win = tabpage_list_wins[i]
        if vim.api.nvim_win_get_buf(win) == buf then
            return win, buf
        end
    end
    return -1, -1
end

-- initialize the variables
function SymbolOutline:inits(source_buf)
    self:init_symbol_infos()
    self.presentings = {}
    self.presentings_item_lens = {}
    self.jump_positions = {}
    vim.t.jump_buf_name = vim.api.nvim_buf_get_name(source_buf)
    vim.t.focused_symbol_ns = vim.api.nvim_create_namespace("FocusedSymbol" .. tab_tag())
end

-- parse the LSP response into symbol_infos
function SymbolOutline:parse(response, indent_num)
    for i = 1, #response do
        local symbol = response[i]
        local kind = symbol["kind"]
        local name = symbol["name"]
        local detail = symbol["detail"]
        if detail ~= nil then
            -- strip newlines from detail
            detail = detail:gsub("\n", ""):gsub("%s+", " ")
        else
            detail = ""
        end
        local symbol_range = symbol["range"]
        if symbol_range == nil then
            symbol_range = symbol["location"]["range"]
        end
        local symbol_start = symbol_range["start"]
        local start_row = symbol_start["line"]
        local start_column = symbol_start["character"]
        local is_end = false
        if next(response, i) == nil then
            is_end = true
        end
        self:add_symbol_info({ indent_num, kind, name, detail, start_row, start_column, is_end })
        if symbol["children"] ~= nil then
            self:parse(symbol["children"], indent_num + 1)
        end
    end
end

function SymbolOutline:merge_same_kind(kind_index, cur_sequence)
    local bottem = markers[1]
    local middle = markers[2]
    -- indexes into symbol_infos
    local kind = 2
    local name = 3
    local detail = 4
    local start_row = 5
    local start_column = 6
    if self.symbol_infos[kind_index][1] == nil then
        return cur_sequence
    end
    local kind_title = " " .. kind_names[kind_index] .. " ::"
    self.presentings[cur_sequence] = kind_title
    self.presentings_item_lens[cur_sequence] = { 0, string.len(kind_title), 0, 0, 0 }
    self.presentings_line_kinds[cur_sequence] = kind_index
    self.jump_positions[cur_sequence] = {}
    cur_sequence = cur_sequence + 1
    for i = 1, #self.symbol_infos[kind_index] do
        local cur = self.symbol_infos[kind_index][i]
        local cur_kind = cur[kind]
        local indent = middle
        if self.symbol_infos[kind_index][i + 1] == nil then
            indent = bottem
        end
        self.presentings[cur_sequence] = table.concat({
            indent,
            icons[cur_kind],
            " ",
            cur[name],
            "  ",
            cur[detail],
            "  [",
            kind_names[cur_kind],
            "] ",
        })
        self.presentings_item_lens[cur_sequence] = {
            string.len(indent),
            string.len(icons[cur_kind]),
            string.len(cur[name]) + 1,
            string.len(cur[detail]),
            string.len(kind_names[cur_kind]) + 4,
        }
        self.presentings_line_kinds[cur_sequence] = kind_index
        self.jump_positions[cur_sequence] = { cur[start_row], cur[start_column] }
        cur_sequence = cur_sequence + 1
    end
    self.presentings[cur_sequence] = ""
    self.presentings_item_lens[cur_sequence] = { 0, 0, 0, 0, 0 }
    self.presentings_line_kinds[cur_sequence] = kind_index
    self.jump_positions[cur_sequence] = {}
    cur_sequence = cur_sequence + 1
    return cur_sequence
end

function SymbolOutline:get_indent_markers(cur, prev, indent_markers)
    -- indexes into symbol_infos
    local indent_num = 1
    local is_end = 7
    -- indent markers
    local bottem = markers[1]
    local middle = markers[2]
    local vert = markers[3]
    local spaces = markers[4]
    local prev_indent = prev[indent_num]
    local cur_indent = cur[indent_num]
    local prev_is_end = prev[is_end]
    local cur_is_end = cur[is_end]
    if cur_indent == 0 then -- top-level indent
        return {}
    end
    if cur_is_end then -- last item on this indent level
        indent_markers[cur_indent] = bottem
    else -- not the last item on this indent level
        indent_markers[cur_indent] = middle
    end
    -- same indent level as the previous item
    if prev_indent == cur_indent then
        return indent_markers
    end
    if cur_indent < prev_indent then -- back to an outer level (ancestor)
        for i = cur_indent + 1, #indent_markers do
            indent_markers[i] = nil
        end
        return indent_markers
    end
    -- different indent level from the previous item
    if prev_is_end then -- previous level was its last item
        indent_markers[prev_indent] = spaces
    else -- previous level was not its last item
        indent_markers[prev_indent] = vert
    end
    return indent_markers
end

-- open the symbol outline window
function SymbolOutline:open_outline_win()
    local outline_tabpage = -1
    local outline_name = ""
    local outline_win, outline_buf = -1, -1
    if self.is_refresh then
        self.is_refresh = false
        vim.api.nvim_set_current_win(self.refresh_outline_win)
        outline_win = self.refresh_outline_win
        outline_buf = self.refresh_outline_buf
    else
        outline_tabpage = vim.api.nvim_get_current_tabpage()
        outline_name = "SymbolOutline" .. tab_tag()
        outline_win, outline_buf = self:get_win_buf_by(outline_name)
        if outline_win == -1 then
            vim.cmd("bot 45vs")
            vim.cmd.edit(outline_name)
            outline_win = vim.api.nvim_get_current_win()
            outline_buf = vim.api.nvim_get_current_buf()
        else
            vim.api.nvim_set_current_win(outline_win)
        end
    end
    vim.opt_local.buftype = "nofile"
    vim.opt_local.bufhidden = "wipe"
    vim.opt_local.buflisted = false
    vim.opt_local.swapfile = false
    vim.opt_local.wrap = false
    vim.opt_local.list = false
    vim.opt_local.number = false
    vim.opt_local.relativenumber = false
    vim.opt_local.filetype = "SymbolOutline"
    return outline_win, outline_buf
end

-- write the content into the buffer
function SymbolOutline:write(outline_buf)
    vim.api.nvim_buf_set_lines(outline_buf, 0, -1, false, self.presentings)
end

-- add highlights to the symbol outline
function SymbolOutline:highlight(outline_buf)
    -- indexes into presentings_line_lens
    local indent_num = 1
    local kind = 2
    local name = 3
    local detail = 4
    local kind_name = 5
    for line = 1, #self.presentings_item_lens do
        local len = self.presentings_item_lens[line]
        -- indent
        local indent_num_len = len[indent_num]
        vim.api.nvim_buf_add_highlight(outline_buf, -1, "SymbolIndent", line - 1, 0, indent_num_len)
        -- icon
        local hl_start_col = len[indent_num]
        local hl_end_col = len[kind] + hl_start_col
        local icon_color = icon_colors[self:get_icon_color_index(line, kind)]
        vim.api.nvim_buf_add_highlight(outline_buf, -1, icon_color, line - 1, hl_start_col, hl_end_col)
        -- name
        hl_start_col = hl_end_col + 1
        hl_end_col = len[name] + hl_start_col
        vim.api.nvim_buf_add_highlight(outline_buf, -1, "SymbolName", line - 1, hl_start_col, hl_end_col)
        -- detail
        hl_start_col = hl_end_col + 1
        hl_end_col = len[detail] + hl_start_col
        vim.api.nvim_buf_add_highlight(outline_buf, -1, "SymbolDetail", line - 1, hl_start_col, hl_end_col)
        -- kind name
        hl_start_col = hl_end_col + 1
        hl_end_col = len[kind_name] + hl_start_col
        vim.api.nvim_buf_add_highlight(outline_buf, -1, "SymbolKindName", line - 1, hl_start_col, hl_end_col)
    end
end

-- locate the cursor's symbol in the current outline window (each subclass implements this)

-- jump to the matching symbol in the source file
function SymbolOutline:jump()
    local jump_buf_name = vim.t.jump_buf_name
    local cur_symbol_row = vim.api.nvim_win_get_cursor(0)[1]
    local jump_position = vim.t.jump_positions[cur_symbol_row]
    if jump_position[1] == nil then
        return
    end
    local jump_row = tonumber(jump_position[1])
    local jump_col = tonumber(jump_position[2])
    local jump_win, jump_buf = self:get_win_buf_by(jump_buf_name)
    if jump_win == -1 then
        local outline_win = vim.api.nvim_get_current_win()
        vim.cmd("to vsplit")
        vim.cmd.edit(jump_buf_name)
        jump_win = vim.api.nvim_get_current_win()
        jump_buf = vim.api.nvim_get_current_buf()
        vim.api.nvim_set_current_win(outline_win)
    end
    vim.api.nvim_win_call(jump_win, function()
        vim.api.nvim_win_set_cursor(jump_win, { jump_row + 1, jump_col })
        vim.cmd.normal("zz")
    end)
    local focused_symbol_ns = vim.t.focused_symbol_ns
    vim.api.nvim_buf_clear_namespace(jump_buf, focused_symbol_ns, 0, -1)
    vim.api.nvim_buf_add_highlight(jump_buf, focused_symbol_ns, "FocusedSymbol", jump_row, jump_col, -1)
end

-- refresh the symbol outline
function SymbolOutline:refresh()
    local jump_win, _ = self:get_win_buf_by(vim.t.jump_buf_name)
    if jump_win == -1 then
        print(">> Corresponding Source File Win Not Exists!")
        return
    end
    self.refresh_outline_win = vim.api.nvim_get_current_win()
    self.refresh_outline_buf = vim.api.nvim_get_current_buf()
    self.is_refresh = true
    vim.api.nvim_win_call(jump_win, function()
        self:open(jump_win)
    end)
end

function SymbolOutline:return_immediately()
    if next(vim.lsp.get_clients({bufnr = 0})) == nil then
        return true
    end
    if vim.t.jump_buf_name == nil then
        return false
    end
    if vim.fn.bufnr(vim.t.jump_buf_name) ~= vim.api.nvim_get_current_buf() then
        return false
    end
    if self.is_refresh then
        return false
    end
    local outline_tabpage = vim.api.nvim_get_current_tabpage()
    local outline_win, _ = self:get_win_buf_by("SymbolOutline" .. tab_tag())
    if outline_win == -1 then
        return false
    end
    if vim.t.outline_type ~= self.outline_type then
        return false
    end
    vim.api.nvim_set_current_win(outline_win)
    self:locate_open_position_in(outline_win)
    return true
end

-- open the symbol outline
function SymbolOutline:open(source_win)
    local source_buf = vim.api.nvim_win_get_buf(source_win)
    self.source_open_row = vim.api.nvim_win_get_cursor(source_win)[1]
    if self:return_immediately() then
        return
    end
    vim.t.outline_type = self.outline_type
    request_document_symbol(source_buf, function(response)
            if response == nil or response[1] == nil then
                print(">> No Symbols But LSP Is Working!")
                return
            end
            self:inits(source_buf)
            self:parse(response, 0)
            self:join()
            local outline_win, outline_buf = self:open_outline_win()
            self:write(outline_buf)
            self:highlight(outline_buf)
            self:locate_open_position_in(outline_win)
            vim.keymap.set("n", "<CR>", function () self:jump() end, { noremap = true, silent = true, buffer = true })
            vim.keymap.set("n", "r", function () self:refresh() end, { noremap = true, silent = true, buffer = true })
            local group = vim.api.nvim_create_augroup("FocusedSymbolAugroup", { clear = true })
            vim.api.nvim_create_autocmd("BufWinLeave",{
                group = group,
                buffer = 0,
                callback = function ()
                    local name = vim.t.jump_buf_name
                    if name == nil or vim.t.focused_symbol_ns == nil then
                        return
                    end
                    local win, jump_buf = self:get_win_buf_by(name)
                    if win == -1 or jump_buf == -1 then
                        return
                    end
                    vim.api.nvim_buf_clear_namespace(jump_buf, vim.t.focused_symbol_ns, 0, -1)
                end,
            })
        end)
end




function SymbolOutlineNested:new()
    local self = setmetatable(SymbolOutline:new(), { __index = SymbolOutlineNested })
    self.outline_type = "nested"
    return self
end

---@override init_symbol_infos
function SymbolOutlineNested:init_symbol_infos()
    self.symbol_infos = {}
end

---@override add_symbol_info
function SymbolOutlineNested:add_symbol_info(i)
    self.symbol_infos[#self.symbol_infos + 1] = i
end

---@override join
function SymbolOutlineNested:join()
    local indent_markers = {}
    local prev = {}
    -- indexes into symbol_infos
    local kind = 2
    local name = 3
    local detail = 4
    local start_row = 5
    local start_column = 6
    for i = 1, #self.symbol_infos do
        local cur = self.symbol_infos[i]
        indent_markers = self:get_indent_markers(cur, prev, indent_markers)
        local indent_join = table.concat(indent_markers)
        local cur_kind = cur[kind]
        self.presentings[i] = table.concat({
            indent_join,
            icons[cur_kind],
            " ",
            cur[name],
            "  ",
            cur[detail],
            "  [",
            kind_names[cur_kind],
            "] ",
        })
        self.presentings_item_lens[i] = {
            string.len(indent_join),
            string.len(icons[cur_kind]),
            string.len(cur[name]) + 1,
            string.len(cur[detail]),
            string.len(kind_names[cur_kind]) + 4,
        }
        self.jump_positions[i] = { cur[start_row], cur[start_column] }
        prev = cur
    end
    vim.t.jump_positions = self.jump_positions
end

---@override locate_open_position_in
function SymbolOutlineNested:locate_open_position_in(outline_win)
    local jump_positions = vim.t.jump_positions
    local left, right = 1, #jump_positions
    local result = -1  -- index of the best match so far
    local target = self.source_open_row - 1

    while left <= right do
        local mid = math.floor((left + right) / 2)
        local jump_row = jump_positions[mid][1]

        if jump_row == target then
            result = mid  -- exact match found
            break
        elseif jump_row < target then
            result = mid  -- remember the closest match below target
            left = mid + 1
        else
            right = mid - 1
        end
    end

    if result ~= -1 then
        vim.api.nvim_win_set_cursor(outline_win, { result, 0 })
        vim.cmd.normal("zz")
    end
end

---@override get_icon_color_index
function SymbolOutlineNested:get_icon_color_index(line, kind)
    return self.symbol_infos[line][kind]
end

vim.api.nvim_create_user_command("OpenSymbolOutlineNested", function()
    SymbolOutlineNested:new():open(0)
end, {})




function SymbolOutlineSorted:new()
    local self = setmetatable(SymbolOutline:new(), { __index = SymbolOutlineSorted })
    self.outline_type = "sorted"
    return self
end

---@override init_symbol_infos
function SymbolOutlineSorted:init_symbol_infos()
    for i in pairs(kind_names) do
        self.symbol_infos[i] = {}
    end
end

---@override add_symbol_info
function SymbolOutlineSorted:add_symbol_info(i)
    local kind = i[2]
    self.symbol_infos[kind][#self.symbol_infos[kind] + 1] = i
end

---@override join
function SymbolOutlineSorted:join()
    local cur_sequence = 1
    for i in pairs(kind_names) do
        cur_sequence = self:merge_same_kind(i, cur_sequence)
    end
    vim.t.jump_positions = self.jump_positions
end

---@override locate_open_position_in
function SymbolOutlineSorted:locate_open_position_in(outline_win)
    local jump_positions = vim.t.jump_positions
    local result = -1
    local target = self.source_open_row - 1
    local pre_jump_row = 0
    for i = 1, #jump_positions do
        local jump_row = jump_positions[i][1]
        if jump_row ~= nil then
            if jump_row == target then
                result = i
                break
            end
            if pre_jump_row < jump_row and jump_row < target then 
                result = i
                pre_jump_row = jump_row
            end
        end
    end
    if result ~= -1 then
        vim.api.nvim_win_set_cursor(outline_win, { result, 0 })
        vim.cmd.normal("zz")
    end
end

---@override get_icon_color_index
function SymbolOutlineSorted:get_icon_color_index(line, kind)
    return self.presentings_line_kinds[line]
end

vim.api.nvim_create_user_command("OpenSymbolOutlineSorted", function()
    SymbolOutlineSorted:new():open(0)
end, {})



-- +-----------------------------------------------+
-- |                                               |
-- |             TOP CODE LOCATION BAR             |
-- |                                               |
-- +-----------------------------------------------+


local LspContext = {}

function LspContext:new()
    self.is_locked = true
    self.symbol_links = {}
    self.ancestor = -1
    for i = 1, vim.api.nvim_buf_line_count(0) do
        self.symbol_links[i] = {}
    end
    return self
end

function LspContext:parse(symbols, parent_line)
    for i = 1, #symbols do
        local symbol = symbols[i]
        local symbol_range = symbol.range
        if symbol_range == nil then
            symbol_range = symbol.location.range
        end
        local start_line = symbol_range.start.line + 1
        local cur_node = self.symbol_links[start_line]

        if cur_node == nil then
            return false
        end

        if next(cur_node) == nil then
            if parent_line == self.ancestor then
                cur_node.parent = start_line
            else
                cur_node.parent = parent_line
            end
            cur_node.start_line = start_line
            cur_node.kind = symbol.kind
            cur_node.name = symbol.name
        end

        local children = symbol.children
        if children ~= nil then
            self:parse(children, start_line)
        end
    end
    return true
end

function LspContext:fill()
    local cur_node = {}
    for i = 1, #self.symbol_links do
        if next(self.symbol_links[i]) ~= nil then
            cur_node = self.symbol_links[i]
        else
            self.symbol_links[i] = cur_node
        end
    end
end

function LspContext:query(line)
    local cur_node = self.symbol_links[line]
    if cur_node == nil or next(cur_node) == nil then
        return {}
    end

    local symbols_chain = {}
    if line ~= cur_node.start_line then
        line = cur_node.start_line
    end

    while true do
        cur_node = self.symbol_links[line]
        table.insert(symbols_chain, cur_node)
        if cur_node.parent == line then
            return symbols_chain
        end
        line = cur_node.parent
    end
end

function LspContext:format(symbols_chain)
    local formatted_text = ""
    if next(symbols_chain) == nil then
        return formatted_text
    end

    for i = #symbols_chain, 1, -1 do
        local node = symbols_chain[i]
        local kind = node.kind
        formatted_text = formatted_text ..
            "%#" .. icon_colors[kind] .. "#" ..
            kind_names[kind] .. ' ' ..
            "%#CursorLine#" .. node.name .. ' > '
    end
    return formatted_text
end

function LspContext:display()
    if self.symbol_links == nil or
       next(self.symbol_links) == nil or
       self.is_locked or
       next(vim.lsp.get_clients({ bufnr = 0 })) == nil then
        return
    end

    local symbols_chain = self:query(vim.fn.line('.'))
    if next(symbols_chain) == nil then
        vim.wo.winbar = " "
        return
    end
    vim.wo.winbar = self:format(symbols_chain)
end

function LspContext:close()
    vim.wo.winbar = ""
end

function LspContext:update()
    self.is_locked = true
    request_document_symbol(0, function(response)
            if response == nil or response[1] == nil then
                return
            end
            if self:parse(response, self.ancestor) == false then
                return
            end
            self:fill()
            self.is_locked = false
            self:display()
        end)
end

function LspContext:schedule(task)
    -- handle only the last request within 250ms so typing does not run a full documentSymbol each time
    local token = (vim.b.lsp_context_token or 0) + 1
    vim.b.lsp_context_token = token
    vim.defer_fn(function()
        if vim.b.lsp_context_token == token then
            task()
        end
    end, LSP_DELAY.context_debounce_ms)
end

-- set up the highlight groups
vim.api.nvim_set_hl(0, 'WinBar', { link = 'CursorLine' })
vim.api.nvim_set_hl(0, 'WinBarNC', { link = 'CursorLine' })

-- create the autocmd group
local lsp_context_group = vim.api.nvim_create_augroup("LspContext", { clear = true })

vim.api.nvim_create_autocmd({"BufEnter", "LspAttach"}, {
    group = lsp_context_group,
    callback = function()
        if next(vim.lsp.get_clients({ bufnr = 0 })) == nil then
            LspContext:close()
            return
        end
        
        local function schedule_update()
            LspContext:schedule(function()
                LspContext:new():update()
            end)
        end
        
        schedule_update()

        if vim.b.lsp_context_autocmd_registered == true then
            return
        end
        vim.b.lsp_context_autocmd_registered = true

        vim.api.nvim_create_autocmd({"TextChanged", "TextChangedT", "InsertLeave"}, {
            buffer = 0,
            group = lsp_context_group,
            callback = schedule_update
        })

        vim.api.nvim_create_autocmd({"CursorMoved"}, {
            buffer = 0,
            group = lsp_context_group,
            callback = function()
                LspContext:display()
            end
        })
    end
})
