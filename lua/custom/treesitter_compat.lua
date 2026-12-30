-- Compatibility shim for nvim-treesitter's frozen `master` branch on Neovim 0.13+.
--
-- nvim-treesitter registers custom query directives/predicates in
-- `lua/nvim-treesitter/query_predicates.lua`. They assume `match[capture]` is a
-- single TSNode, but on Neovim 0.13 it is a list of nodes (`TSNode[]`). Passing
-- that list to `vim.treesitter.get_node_text()` throws:
--   attempt to call method 'range' (a nil value)
--
-- This affects YAML files with bash heredocs (via `#downcase!` in bash
-- injections), Markdown fenced code blocks (`#set-lang-from-info-string!`),
-- and HTML script/style tags (`#set-lang-from-mimetype!`).

local query = vim.treesitter.query

local function first_node(captures, id)
  local nodes = captures[id]
  if type(nodes) == 'table' then
    return nodes[1]
  end
  return nodes
end

local html_script_type_languages = {
  importmap = 'json',
  module = 'javascript',
  ['application/ecmascript'] = 'javascript',
  ['text/ecmascript'] = 'javascript',
}

local language_aliases = {
  ex = 'elixir',
  pl = 'perl',
  sh = 'bash',
  uxn = 'uxntal',
  ts = 'typescript',
}

local function lang_from_info_string(alias)
  local match = vim.filetype.match { filename = 'a.' .. alias }
  return match or language_aliases[alias] or alias
end

local M = {}

function M.setup()
  query.add_directive('set-lang-from-mimetype!', function(captures, _, bufnr, pred, metadata)
    local node = first_node(captures, pred[2])
    if not node then
      return
    end
    local value = vim.treesitter.get_node_text(node, bufnr)
    local configured = html_script_type_languages[value]
    if configured then
      metadata['injection.language'] = configured
    else
      local parts = vim.split(value, '/', {})
      metadata['injection.language'] = parts[#parts]
    end
  end, { force = true })

  query.add_directive('set-lang-from-info-string!', function(captures, _, bufnr, pred, metadata)
    local node = first_node(captures, pred[2])
    if not node then
      return
    end
    local info = vim.treesitter.get_node_text(node, bufnr):lower()
    metadata['injection.language'] = lang_from_info_string(info)
  end, { force = true })

  query.add_directive('downcase!', function(captures, _, bufnr, pred, metadata)
    local id = pred[2]
    local node = first_node(captures, id)
    if not node then
      return
    end
    local text = vim.treesitter.get_node_text(node, bufnr, { metadata = metadata[id] }) or ''
    if not metadata[id] then
      metadata[id] = {}
    end
    metadata[id].text = string.lower(text)
  end, { force = true })

  query.add_predicate('nth?', function(captures, _, _, pred)
    local node = first_node(captures, pred[2])
    local n = tonumber(pred[3])
    if node and node:parent() and node:parent():named_child_count() > n then
      return node:parent():named_child(n) == node
    end
    return false
  end, { force = true })

  query.add_predicate('is?', function(captures, _, bufnr, pred)
    local node = first_node(captures, pred[2])
    if not node then
      return true
    end
    local _, _, kind = require('nvim-treesitter.locals').find_definition(node, bufnr)
    return vim.tbl_contains({ unpack(pred, 3) }, kind)
  end, { force = true })

  query.add_predicate('kind-eq?', function(captures, _, _, pred)
    local node = first_node(captures, pred[2])
    if not node then
      return true
    end
    return vim.tbl_contains({ unpack(pred, 3) }, node:type())
  end, { force = true })
end

return M
