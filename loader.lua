--[[
    Universal Menu — loader (точка входа для loadstring).
    Запуск в игре:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/robAnikAi/universal-menu/main/loader.lua"))()

    Этот файл — шаблон. build.mjs подставляет сюда адреса частей payload
    и секрет, после чего сохраняет готовый loader.lua в корень проекта.
]]

local PAYLOAD_PARTS = {
    "https://raw.githubusercontent.com/robAnikAi/universal-menu/main/dist/payload.001.txt",
    "https://raw.githubusercontent.com/robAnikAi/universal-menu/main/dist/payload.002.txt",
    "https://raw.githubusercontent.com/robAnikAi/universal-menu/main/dist/payload.003.txt",
    "https://raw.githubusercontent.com/robAnikAi/universal-menu/main/dist/payload.004.txt",
    "https://raw.githubusercontent.com/robAnikAi/universal-menu/main/dist/payload.005.txt",
    "https://raw.githubusercontent.com/robAnikAi/universal-menu/main/dist/payload.006.txt",
    "https://raw.githubusercontent.com/robAnikAi/universal-menu/main/dist/payload.007.txt",
}
local SECRET = "Um7xQ2pLk9VzR4tNw8Yc3Hb6"

local function notify(text)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Universal Menu",
            Text = tostring(text),
            Duration = 8,
        })
    end)
end

local function fail(text)
    warn("[UniversalMenu] " .. tostring(text))
    notify(text)
end

-- GET-запрос через то, что умеет исполнитель
local function fetchUrl(url)
    local ok, res = pcall(function() return game:HttpGet(url) end)
    if ok and type(res) == "string" and #res > 0 then return res end
    ok, res = pcall(function() return game:HttpGetAsync(url) end)
    if ok and type(res) == "string" and #res > 0 then return res end
    if type(request) == "function" then
        local ok2, r = pcall(request, { Url = url, Method = "GET" })
        if ok2 and type(r) == "table" and type(r.Body) == "string" then return r.Body end
    end
    if type(http_request) == "function" then
        local ok2, r = pcall(http_request, { Url = url, Method = "GET" })
        if ok2 and type(r) == "table" and type(r.Body) == "string" then return r.Body end
    end
    if type(syn) == "table" and type(syn.request) == "function" then
        local ok2, r = pcall(syn.request, { Url = url, Method = "GET" })
        if ok2 and type(r) == "table" and type(r.Body) == "string" then return r.Body end
    end
    return nil
end

-- @decrypt:start
-- Расшифровка payload: base64 -> XOR (Lehmer PRNG) -> LZ4 block.
-- Тот же алгоритм, что в build.mjs. Чистая арифметика: работает без bit32, в любом Lua.
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function b64decode(s)
    local out = {}
    local n = 0
    local buffer = 0
    local bits = 0
    for i = 1, #s do
        local c = string.sub(s, i, i)
        if c ~= "=" then
            local v = string.find(B64, c, 1, true)
            if v then
                buffer = buffer * 64 + (v - 1)
                bits = bits + 6
                if bits >= 8 then
                    bits = bits - 8
                    local pow = 2 ^ bits
                    local byte = math.floor(buffer / pow)
                    buffer = buffer - byte * pow
                    n = n + 1
                    out[n] = string.char(byte)
                end
            end
        end
    end
    return table.concat(out)
end

local function bxor(a, b)
    local r, bitv = 0, 1
    while a > 0 or b > 0 do
        local x = a % 2
        local y = b % 2
        if x ~= y then r = r + bitv end
        a = math.floor(a / 2)
        b = math.floor(b / 2)
        bitv = bitv * 2
    end
    return r
end

local function lz4decode(src)
    local out = {}
    local n = 0
    local i = 1
    local len = #src
    while i <= len do
        local token = string.byte(src, i)
        i = i + 1
        local litLen = math.floor(token / 16)
        if litLen == 15 then
            while true do
                local b = string.byte(src, i)
                i = i + 1
                litLen = litLen + b
                if b ~= 255 then break end
            end
        end
        for _ = 1, litLen do
            n = n + 1
            out[n] = string.sub(src, i, i)
            i = i + 1
        end
        if i > len then break end
        local offset = string.byte(src, i) + string.byte(src, i + 1) * 256
        i = i + 2
        local matchLen = token % 16
        if matchLen == 15 then
            while true do
                local b = string.byte(src, i)
                i = i + 1
                matchLen = matchLen + b
                if b ~= 255 then break end
            end
        end
        matchLen = matchLen + 4
        local start = n - offset + 1
        for k = 0, matchLen - 1 do
            n = n + 1
            out[n] = out[start + k]
        end
    end
    return table.concat(out)
end

local function decrypt(b64, secret)
    local data = b64decode(b64)
    local state = 7
    for i = 1, #secret do
        state = (state * 131 + string.byte(secret, i)) % 2147483647
    end
    if state <= 1 then state = 1234567 end
    local packed = {}
    for i = 1, #data do
        state = (state * 48271) % 2147483647
        local k = state % 256
        packed[i] = string.char(bxor(string.byte(data, i), k))
    end
    return lz4decode(table.concat(packed))
end
-- @decrypt:end

-- скачиваем части payload и склеиваем в одну base64-строку
-- (строки-заголовки, которые начинаются с "!", отбрасываем)
local parts = {}
for i = 1, #PAYLOAD_PARTS do
    local chunk = fetchUrl(PAYLOAD_PARTS[i])
    if not chunk or #chunk == 0 then
        fail("Не удалось скачать меню. Проверь соединение с интернетом и попробуй ещё раз.")
        return
    end
    -- Заголовок части начинается с "!". В Lua "^" — якорь только в начале всего
    -- паттерна, поэтому срезаем отдельно в начале чанка и после перевода строки.
    chunk = chunk:gsub("^![^%c]*", "")
    chunk = chunk:gsub("%c![^%c]*", "")
    parts[i] = (chunk:gsub("%s+", ""))
end

local okDec, source = pcall(decrypt, table.concat(parts), SECRET)
if not okDec or type(source) ~= "string" then
    fail("Не удалось расшифровать меню. Попробуй позже.")
    return
end

local menuChunk = loadstring(source)
if not menuChunk then
    fail("Не удалось подготовить меню к запуску. Попробуй позже.")
    return
end

local okRun, runErr = pcall(menuChunk)
if not okRun then
    fail("Ошибка запуска меню: " .. tostring(runErr))
end
