
(function()
    repeat task.wait() until game:IsLoaded()

    -- service
    local CoreGui = game:GetService("CoreGui")
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")

    -- Aliases 
    local pcall_local = pcall
    local task_wait = task.wait
    local task_spawn = task.spawn
    local os_clock = os.clock
    local tostring_local = tostring
    local type_local = type
    local ipairs_local = ipairs
    local math_abs = math.abs

    local origTick = rawget(_G, "origTick") or (tick or os_clock)

    -- Configuración
    local WEBSOCKET_URL = "ws://127.0.0.1:51948"
    local MIN_DELAY = 0.005

    local function prints(msg)
        print("[AutoJoiner]: " .. tostring(msg))
    end

    prints("Script iniciado (wsp)")

    -- ---------- Chilli GUI ( debounce) ----------
    local chilli_cache = nil
    local chilli_cache_time = 0
    local CHILLI_CACHE_TTL = 1

    local function find_chilli_root()
        local now = os_clock()
        if chilli_cache and (now - chilli_cache_time) < CHILLI_CACHE_TTL then
            return chilli_cache
        end
        local chilli = CoreGui:FindFirstChild("ChilliLibUI")
        if chilli then
            chilli_cache = chilli
            chilli_cache_time = now
            return chilli
        end
        for _,v in ipairs_local(CoreGui:GetDescendants()) do
            if v:IsA("ScreenGui") and v.Name == "ChilliLibUI" then
                chilli_cache = v
                chilli_cache_time = now
                return v
            end
        end
        chilli_cache = nil
        chilli_cache_time = now
        return nil
    end

    local function find_job_elements()
        local chilli = find_chilli_root()
        if not chilli then return nil, nil end
        local jobTextBox, joinButton = nil, nil

        for _,v in ipairs_local(chilli:GetDescendants()) do
            if jobTextBox and joinButton then break end
            if v:IsA("TextBox") and v.Visible and not jobTextBox then
                local placeholder = (v.PlaceholderText and v.PlaceholderText:lower()) or ""
                if placeholder:match("job") then
                    jobTextBox = v
                else
                    local p = v.Parent
                    local foundLabel = false
                    while p do
                        for _,c in ipairs_local(p:GetChildren()) do
                            if c:IsA("TextLabel") and type_local(c.Text) == "string" and c.Text:lower():match("job") then
                                foundLabel = true
                                break
                            end
                        end
                        if foundLabel then break end
                        p = p.Parent
                    end
                    if foundLabel then jobTextBox = v end
                end
            end
            if v:IsA("TextButton") and type_local(v.Text) == "string" and not joinButton then
                local tl = v.Text:lower()
                if tl:match("join") and tl:match("job") then
                    joinButton = v
                end
            end
        end

        if not jobTextBox then
            local tbCount = 0
            for _,v in ipairs_local(chilli:GetDescendants()) do
                if v:IsA("TextBox") then
                    tbCount = tbCount + 1
                    jobTextBox = v
                end
            end
            if tbCount ~= 1 then jobTextBox = nil end
        end

        return jobTextBox, joinButton
    end

    -- lol
    local getconnections_local = getconnections
    local firesignal_local = firesignal

    -- Robust click 
    local function click_button_real(btn)
        if not btn then return false end
        local fired = false

        if getconnections_local then
            local ok, conns = pcall_local(getconnections_local, btn.MouseButton1Click)
            if ok and type(conns) == "table" then
                for _,c in ipairs_local(conns) do
                    pcall_local(function() if c and c.Fire then c:Fire(); fired = true end end)
                end
            end
            local ok2, conns2 = pcall_local(getconnections_local, btn.Activated)
            if ok2 and type(conns2) == "table" then
                for _,c in ipairs_local(conns2) do
                    pcall_local(function() if c and c.Fire then c:Fire(); fired = true end end)
                end
            end
        end

        if firesignal_local then
            pcall_local(function() firesignal_local(btn.MouseButton1Click) end)
            pcall_local(function() firesignal_local(btn.Activated) end)
        end

        pcall_local(function() if btn.Click then btn:Click(); fired = true end end)

        if not fired then
            local success_vim, vim = pcall_local(function() return game:GetService("VirtualInputManager") end)
            if success_vim and vim and btn.AbsolutePosition and btn.AbsoluteSize then
                pcall_local(function()
                    local absPos = btn.AbsolutePosition
                    local absSize = btn.AbsoluteSize
                    local x = absPos.X + absSize.X/2
                    local y = absPos.Y + absSize.Y/2
                    if vim.SendMouseButtonEvent then
                        vim:SendMouseButtonEvent(x, y, 0, true, game, 1)
                        task_wait(0.002)
                        vim:SendMouseButtonEvent(x, y, 0, false, game, 1)
                        fired = true
                    elseif vim.SendMouseButton then
                        vim:SendMouseButton(x, y, true)
                        task_wait(0.002)
                        vim:SendMouseButton(x, y, false)
                        fired = true
                    end
                end)
            end
        end

        if not fired and btn.Parent then
            for _,child in ipairs_local(btn.Parent:GetChildren()) do
                if child:IsA("TextButton") then
                    pcall_local(function()
                        if child.Click then child:Click(); fired = true end
                        if getconnections_local then
                            local okc, cc = pcall_local(getconnections_local, child.MouseButton1Click)
                            if okc and type(cc) == "table" then
                                for _,c in ipairs_local(cc) do
                                    pcall_local(function() if c and c.Fire then c:Fire(); fired = true end end)
                                end
                            end
                        end
                    end)
                end
            end
        end
        return fired
    end

    -- do_join: writes job id y clickea ( CaptureFocus -> Text -> FocusLost -> ReleaseFocus)
    local function do_join(jobId)
        if not jobId then return end
        local box, btn = find_job_elements()
        if not box then
            prints("TextBox no encontrado (do_join). Intentando re-cache en 0.05s")
            task_wait(0.05)
            box, btn = find_job_elements()
            if not box then
                prints("Sigue sin encontrarse TextBox; abortando join para: " .. tostring_local(jobId))
                return
            end
        end

        -- CaptureFocus -> set text -> trigger FocusLost -> ReleaseFocus
        pcall_local(function() if box and box.CaptureFocus then box:CaptureFocus() end end)
        pcall_local(function() if box then box.Text = tostring_local(jobId) end end)

        pcall_local(function()
            if firesignal_local then
                firesignal_local(box.FocusLost)
            else
                if getconnections_local then
                    local ok, conns = pcall_local(getconnections_local, box.FocusLost)
                    if ok and type(conns) == "table" then
                        for _,c in ipairs_local(conns) do
                            pcall_local(function() if c and c.Fire then c:Fire() end end)
                        end
                    end
                end
            end
        end)

        pcall_local(function() if box and box.ReleaseFocus then box:ReleaseFocus() end end)

        -- chilli gui
        if not btn then
            local chilli = find_chilli_root()
            if chilli then
                for _,v in ipairs_local(chilli:GetDescendants()) do
                    if v:IsA("TextButton") and type_local(v.Text) == "string" then
                        if v.Text:lower() == "server" then
                            pcall_local(function() if firesignal_local then firesignal_local(v.MouseButton1Click) end end)
                            break
                        end
                    end
                end
                task_wait(0.02)
                _, btn = find_job_elements()
            end
        end

        if not btn then
            prints("Botón Join no encontrado después de escribir JobID: " .. tostring_local(jobId))
            return
        end

        -- try getconnections[1]:Fire() 
        local fired = false
        if getconnections_local then
            local ok, conns = pcall_local(getconnections_local, btn.MouseButton1Click)
            if ok and type(conns) == "table" and #conns >= 1 then
                pcall_local(function()
                    local c0 = conns[1]
                    if c0 and c0.Fire then
                        c0:Fire()
                        fired = true
                    end
                end)
            end
        end

        -- fallback 
        if not fired then
            fired = click_button_real(btn)
        end

        prints(string.format("Join intentado para %s | Resultado: %s", tostring_local(jobId), tostring(fired and "CLICKED" or "FAILED")))
    end

    -- detect websocket executor
    local function get_ws_connect()
        if type(WebSocket) == "table" and (WebSocket.connect or WebSocket.Connect) then
            return WebSocket.connect or WebSocket.Connect
        end
        if rawget(_G, "syn") and syn.websocket and syn.websocket.connect then
            return syn.websocket.connect
        end
        if rawget(_G, "KrnlWebSocket") and KrnlWebSocket.connect then
            return KrnlWebSocket.connect
        end
        if rawget(_G, "http") and http.websocket then
            return http.websocket
        end
        return nil
    end

    local wsConnect = get_ws_connect()
    if not wsConnect then
        warn("[AutoJoiner] WebSocket no soportado por este executor.")
        return
    end

    -- auto start ws
    local function socket_loop()
        while true do
            prints("Conectando a WebSocket...")
            local ok, ws = pcall_local(function() return wsConnect(WEBSOCKET_URL) end)
            if ok and ws then
                prints("WebSocket conectado")
                local closed = false

                pcall_local(function()
                    ws.OnMessage:Connect(function(msg)
                        if not msg then return end
                        local s = tostring_local(msg)
                        prints("Job recibido: " .. s)
                        if type_local(s) == "string" and s:find("TeleportService") then
                            local func, err = loadstring(s)
                            if func then
                                pcall_local(func)
                            else
                                prints("Error al compilar string recibido: " .. tostring(err))
                            end
                        else
                            -- join
                            task_spawn(function() 
                                -- sync gui
                                task_wait(0.01)
                                do_join(s)
                            end)
                        end
                    end)
                end)

                pcall_local(function()
                    ws.OnClose:Connect(function()
                        closed = true
                        prints("WebSocket cerrado, reconectando en 1s...")
                    end)
                end)

                -- esperar hasta que se cierre
                repeat task_wait(0.1) until closed
                prints("Conexión WS finalizada, reintentando...")
                task_wait(1)
            else
                prints("Error al conectar WS, reintentando en 1s...")
                task_wait(1)
            end
        end
    end

    -- run  socket
    task_spawn(function()
        -- pequeño delay para dar tiempo a que CoreGui y Chilli se inicialicen
        task_wait(0.15)
        socket_loop()
    end)

    -- clean
    local function cleanup_on_leave()
        prints("Player left / cleaning up (no GUI creado).")
    end

    local lp = Players.LocalPlayer
    if lp then
        Players.PlayerRemoving:Connect(function(pl)
            if pl == lp then cleanup_on_leave() end
        end)
        pcall_local(function()
            lp.AncestryChanged:Connect(function()
                if not lp:IsDescendantOf(game) then cleanup_on_leave() end
            end)
        end)
    else
        Players.PlayerAdded:Connect(function(pl)
            if pl == Players.LocalPlayer then
                lp = pl
                Players.PlayerRemoving:Connect(function(p2) if p2 == lp then cleanup_on_leave() end end)
                pcall_local(function()
                    lp.AncestryChanged:Connect(function()
                        if not lp:IsDescendantOf(game) then cleanup_on_leave() end
                    end)
                end)
            end
        end)
    end

end)()
