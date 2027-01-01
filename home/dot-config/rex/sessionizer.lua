-- Sessionizer: pick a project folder with fzf and switch to its Rex session,
-- creating the session first if it doesn't exist yet. Sessions that don't
-- belong to any listed folder are offered too.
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

-- 2. Index the existing sessions by label, to mark their folders in the picker.
local sessions, list_err = rex.call("session.list")
if not sessions then -- show why before the pane closes
  print(list_err)
  rex.sleep(5)
  return
end
local session_ids = {}
for _, s in ipairs(sessions.sessions or {}) do
  if s.label then session_ids[s.label] = s.session_id end
end

-- 3. Let the user pick one. Each line is "target<TAB>display text": fzf shows
-- and searches only the display text, and prints only the target, which is a
-- session ID if the session exists and a folder path otherwise.
local function session_line(session_id, text)
  return session_id .. "\t\27[32m● " .. text .. "\27[0m"
end

local folder_lines = {}
local listed = {} -- IDs of the sessions shown as a folder
for _, path in ipairs(folders) do
  local id = session_ids[session_name(path)]
  if id then listed[id] = true end
  folder_lines[#folder_lines + 1] = id and session_line(id, path)
                                    or path .. "\t  " .. path
end

-- --tac reverses the input, so the sessions without a folder go first here to
-- appear below the folders.
local lines = {}
for _, s in ipairs(sessions.sessions or {}) do
  if not listed[s.session_id] then
    local label = s.label ~= "" and s.label or s.session_id
    lines[#lines + 1] = session_line(s.session_id, label)
  end
end
for _, line in ipairs(folder_lines) do lines[#lines + 1] = line end

local picked = rex.exec({ "fzf", "--reverse", "--tac", "--no-sort", "--ansi",
                          "--delimiter=\t", "--with-nth=2", "--accept-nth=1",
                          "--style=full", "--highlight-line",
                          "--info=inline-right",
                          "--list-label= Projects ",
                          "--ghost=Pick a project" },
                        { stdin = table.concat(lines, "\n") .. "\n" })
if not picked or not picked.ok then return end -- fzf missing, or Esc pressed
local target = picked.stdout:gsub("\n+$", "")
if target == "" then return end

-- 4. If a folder without a session was picked, create one with a shell there.
local session_id = target
if target:sub(1, 1) == "/" then
  local created, err = rex.call("session.create", {
    label = session_name(target),
    initial_windows = { {
      layout = rex.layout.block{
        flavor  = "com.superlogical.terminal.shell",
        options = { cwd = target },
      },
    } },
  })
  if not created then error(err, 0) end
  session_id = created.session_id
end

-- 5. Show it in the Rex app. This needs Remote Control turned on in
-- Rex Settings > Rex Server. On failure, show why before the pane closes.
local ok, err = pcall(rex.client.queue, "session.select", { session_id = session_id })
if not ok then
  print(err)
  rex.sleep(5)
end
