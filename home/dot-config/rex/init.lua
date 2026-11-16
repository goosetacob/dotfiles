-- Rex configuration, migrated from tmux and Ghostty

-- cmd+k: clear the terminal instead of opening the session picker (user's choice)
rex.bind("cmd+k", "com.superlogical.terminal.clear")
rex.bind("shift+cmd+k", "session.switch")

-- tmux (~/.config/tmux/tmux.conf), prefix ctrl+a
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })
rex.bind("ctrl+a>s", "pane.split", { direction = "down" })
rex.bind("ctrl+a>v", "pane.split", { direction = "right" })
rex.bind("ctrl+a>shift+,", "pane.resize", { amount = 10, direction = "left" })
rex.bind("ctrl+a>shift+.", "pane.resize", { amount = 10, direction = "right" })
rex.bind("ctrl+a>shift+=", "pane.resize", { amount = 10, direction = "down" })
rex.bind("ctrl+a>-", "pane.resize", { amount = 10, direction = "up" })
rex.bind("ctrl+a>p", "session.previous")
rex.bind("ctrl+a>n", "session.next")
rex.bind("ctrl+a>h", "client.tab.goto", { index = 1 })

-- tmux.conf:62-64 `bind j/k/l if-shell 'tmux select-window -t :N' '' 'new-window -t :N'`:
-- go to tab N, or open a new tab when there are fewer than N.
-- Unlike tmux, the new tab goes at the end rather than at position N.
rex.action{
  name  = "goto_or_new_tab",
  title = "Go to Tab, Opening It If Missing",
  args  = { index = "integer" },
  run   = function(ctx, args)
    local view, err = rex.session.view{}
    if not view then error(err, 0) end

    local tab = (view.windows or {})[args.index]
    local window_id = tab and tab.window_id
    
    if not window_id then
      -- Get current working directory from the focused block's foreground process
      local cwd = nil
      if ctx.block_id then
        local proc_result = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
        if proc_result and proc_result.foreground and proc_result.foreground.cwd then
          cwd = proc_result.foreground.cwd
        end
      end

      local layout_options = nil
      if cwd then
        layout_options = { cwd = cwd }
      end

      local created, err = rex.session.new_window{
        layout = rex.layout.block{
          flavor = "com.superlogical.terminal.shell",
          options = layout_options
        },
      }
      if not created then error(err, 0) end
      window_id = created.window_id
      
      -- Focus the window in the session (it becomes active window)
      rex.session.focus_window{ window_id = window_id }
      
      -- Navigate to the new window in the client
      rex.client.queue("session.select", { 
        session_id = ctx.session_id, 
        window_id = window_id 
      })
    else
      -- Tab exists, navigate to it
      rex.session.focus_window{ window_id = window_id }
      rex.client.queue("client.tab.goto", { index = args.index })
    end
  end,
}
rex.bind("ctrl+a>j", "goto_or_new_tab", { index = 2 })
rex.bind("ctrl+a>k", "goto_or_new_tab", { index = 3 })
rex.bind("ctrl+a>l", "goto_or_new_tab", { index = 4 })

-- tmux.conf:26 `bind r source-file ...`: reload the Rex config instead.
rex.bind("ctrl+a>r", "client.config.reload")

-- tmux.conf:75-76 `bind-key -n C-S-Left/Right swap-window`
rex.bind("ctrl+shift+left", "client.tab.move.backward")
rex.bind("ctrl+shift+right", "client.tab.move.forward")

-- tmux built-in prefix keys (not in tmux.conf, but tmux provides them)
rex.bind("ctrl+a>c", "client.tab.new")                         -- new-window
rex.bind("ctrl+a>x", "pane.close")                             -- kill-pane
rex.bind("ctrl+a>shift+7", "client.tab.close")                 -- & kill-window
rex.bind("ctrl+a>z", "pane.zoom")                              -- resize-pane -Z
rex.bind("ctrl+a>o", "pane.focus_next")                        -- select-pane -t :.+
rex.bind("ctrl+a>;", "pane.focus_previous")                    -- last-pane
rex.bind("ctrl+a>left", "pane.focus", { direction = "left" })
rex.bind("ctrl+a>right", "pane.focus", { direction = "right" })
rex.bind("ctrl+a>up", "pane.focus", { direction = "up" })
rex.bind("ctrl+a>down", "pane.focus", { direction = "down" })
for i = 1, 9 do
  rex.bind("ctrl+a>" .. i, "client.tab.goto", { index = i })  -- select-window -t :N
end
rex.bind("ctrl+a>,", "client.tab.rename")                      -- rename-window
rex.bind("ctrl+a>shift+4", "session.rename")                   -- $ rename-session
rex.bind("ctrl+a>shift+[", "pane.move", { direction = "left" })  -- { swap-pane -U
rex.bind("ctrl+a>shift+]", "pane.move", { direction = "right" }) -- } swap-pane -D
rex.bind("ctrl+a>shift+1", "pane.move_to_new_tab")             -- ! break-pane
rex.bind("ctrl+a>shift+9", "session.previous")                 -- ( switch-client -p
rex.bind("ctrl+a>shift+0", "session.next")                     -- ) switch-client -n
rex.bind("ctrl+a>w", "session.switch")                         -- choose-tree
rex.bind("ctrl+a>pageup", "client.scroll.page_up")             -- copy-mode (scrolling only)
rex.bind("ctrl+a>/", "client.find.open")                       -- search

-- tmux.conf:65 `bind f display-popup ... tmux-sessionizer`: the same picker,
-- in a floating pane that closes when fzf exits. See sessionizer.lua.
rex.action{
  name  = "sessionizer",
  title = "Open Sessionizer",
  run   = function(ctx, args)
    local script = os.getenv("HOME") .. "/.config/rex/sessionizer.lua"
    local _, err = rex.session.new_layer{
      bounds = { 0.25, 0.125, 0.5, 0.75 }, -- 50% wide, 75% tall, centered
      focus  = true,
      layout = rex.layout.block{
        flavor  = "com.superlogical.terminal.shell",
        options = { command = { "rex", "do", script } },
      },
    }
    if err then error(err, 0) end
  end,
}
rex.bind("ctrl+a>f", "sessionizer")

-- Tab navigation: previous/next with wrap-around
rex.action{
  name  = "tab_previous",
  title = "Go to Previous Tab",
  run   = function(ctx, args)
    local view, err = rex.session.view{}
    if not view then error(err, 0) end

    local windows = view.windows or {}
    if #windows == 0 then return end

    -- Find current active window index
    local current_index = nil
    for i, w in ipairs(windows) do
      if w.window_id == view.active_window_id then
        current_index = i
        break
      end
    end

    if not current_index then return end

    -- Calculate previous index (wrap around)
    local prev_index = current_index - 1
    if prev_index < 1 then
      prev_index = #windows
    end

    rex.client.queue("client.tab.goto", { index = prev_index })
  end,
}
rex.action{
  name  = "tab_next",
  title = "Go to Next Tab",
  run   = function(ctx, args)
    local view, err = rex.session.view{}
    if not view then error(err, 0) end

    local windows = view.windows or {}
    if #windows == 0 then return end

    -- Find current active window index
    local current_index = nil
    for i, w in ipairs(windows) do
      if w.window_id == view.active_window_id then
        current_index = i
        break
      end
    end

    if not current_index then return end

    -- Calculate next index (wrap around)
    local next_index = current_index + 1
    if next_index > #windows then
      next_index = 1
    end

    rex.client.queue("client.tab.goto", { index = next_index })
  end,
}
rex.bind("ctrl+a>[", "tab_previous")
rex.bind("ctrl+a>]", "tab_next")

-- Ghostty (~/.config/ghostty/config)
rex.bind("shift+cmd+r", "client.config.reload")
