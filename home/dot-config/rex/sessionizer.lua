-- Sessionizer: pick a project folder with fzf and switch to its Rex session,
-- creating the session first if it doesn't exist yet.
--
-- Run with `rex do ~/.config/rex/sessionizer.lua` from inside a terminal;
-- init.lua binds ctrl+a>f to open it in a floating pane.

local home = os.getenv("HOME")

-- Folders whose subfolders are offered in the picker.
local projects = home .. "/Projects"

-- Folders inside ~/Projects that hold projects of their own. Their subfolders
-- are offered too, and named "group-project", such as "zeus-api".
local groups = { "infrastructure", "zeus", "dna-models" }

-- Returns the visible subfolders of dir, one path per entry.
local function subfolders(dir)
  local r = rex.exec({ "find", dir, "-mindepth", "1", "-maxdepth", "1",
                       "-type", "d", "-not", "-name", ".*" })
  local found = {}
  if r and r.ok then
    for path in r.stdout:gmatch("[^\n]+") do
      found[#found + 1] = path
    end
  end
  return found
end

local function is_group(path)
  for _, group in ipairs(groups) do
    if path == projects .. "/" .. group then return true end
  end
  return false
end

-- Session name for a folder: "group-project" inside a group, otherwise the
-- folder's own name. Dots become underscores, as in tmux-sessionizer.
local function session_name(path)
  local name = path:match("([^/]+)$")
  for _, group in ipairs(groups) do
    local prefix = projects .. "/" .. group .. "/"
    if path:sub(1, #prefix) == prefix then
      name = group .. "-" .. path:sub(#prefix + 1)
    end
  end
  return (name:gsub("%.", "_"))
end

-- 1. Collect the candidate folders.
local folders = { home }
for _, path in ipairs(subfolders(projects)) do
  if not is_group(path) then folders[#folders + 1] = path end
end
for _, group in ipairs(groups) do
  for _, path in ipairs(subfolders(projects .. "/" .. group)) do
    folders[#folders + 1] = path
  end
end
table.sort(folders, function(a, b) return a > b end)

-- 2. Let the user pick one. fzf draws on the terminal and prints the choice.
local picked = rex.exec({ "fzf", "--reverse", "--tac", "--no-sort" },
                        { stdin = table.concat(folders, "\n") .. "\n" })
if not picked or not picked.ok then return end -- fzf missing, or Esc pressed
local folder = picked.stdout:gsub("\n+$", "")
if folder == "" then return end

-- 3. Find the folder's session, or create it with a shell in that folder.
local name = session_name(folder)
local session_id

local sessions = rex.call("session.list")
for _, s in ipairs(sessions and sessions.sessions or {}) do
  if s.label == name then session_id = s.session_id end
end

if not session_id then
  local created, err = rex.call("session.create", {
    label = name,
    initial_windows = { {
      layout = rex.layout.block{
        flavor  = "com.superlogical.terminal.shell",
        options = { cwd = folder },
      },
    } },
  })
  if not created then error(err, 0) end
  session_id = created.session_id
end

-- 4. Show it in the Rex app. This needs Remote Control turned on in
-- Rex Settings > Rex Server. On failure, show why before the pane closes.
local ok, err = pcall(rex.client.queue, "session.select", { session_id = session_id })
if not ok then
  print(err)
  rex.sleep(5)
end
