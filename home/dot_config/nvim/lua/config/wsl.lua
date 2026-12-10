-- WSL only (required from options.lua): makes `gx`, `:Open` and anything else
-- that calls vim.ui.open() hand files and links to Windows.
--
-- The built-in version tries xdg-open, then wslview, then explorer.exe, and
-- gives explorer.exe the Linux path as it is, so Explorer can't find
-- /home/... and opens Documents instead. explorer.exe also exits 1 even when
-- it worked, which `gx` reports as a failure.

local M = {}

-- Windows path for a local path, or nil and an error.
function M.to_windows(path)
  if path:match("^file://") then
    path = vim.uri_to_fname(path)
  end
  -- Expands ~ and $VARS like the built-in, then makes it absolute
  path = vim.fn.fnamemodify(vim.fs.normalize(path), ":p")
  local res = vim.system({ "wslpath", "-w", path }, { text = true }):wait()
  if res.code ~= 0 then
    return nil, ("wslpath -w %s: %s"):format(path, vim.trim(res.stderr or ""))
  end
  return vim.trim(res.stdout), nil
end

-- Same contract as the built-in (:h vim.ui.open()): returns a vim.SystemObj, or
-- nil and an error message. `opt.cmd` still works, with the path unconverted.
local builtin = vim.ui.open
function vim.ui.open(path, opt)
  vim.validate("path", path, "string")
  if opt and opt.cmd then
    return builtin(path, opt)
  end

  local target = path
  -- Links (https:, mailto:) and Windows paths (C:\...) go to Windows as they are
  if path:match("^file://") or not path:match("^%w+:") then
    local err
    target, err = M.to_windows(path)
    if not target then
      return nil, "vim.ui.open: " .. err
    end
  end

  local obj = vim.system({ "explorer.exe", target }, { text = true, detach = true })
  -- A stand-in for the real object whose wait() reports explorer.exe's
  -- usual exit code 1 as 0. Everything else goes to the real object.
  local proxy = setmetatable({}, {
    __index = function(_, key)
      local v = obj[key]
      if type(v) == "function" then
        return function(_, ...)
          return v(obj, ...)
        end
      end
      return v
    end,
  })
  function proxy.wait(_, timeout)
    local res = obj:wait(timeout)
    if res and res.code == 1 then
      res = vim.tbl_extend("force", res, { code = 0 })
    end
    return res
  end
  return proxy, nil
end

return M
