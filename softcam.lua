addon.name = 'softcam';
addon.author = 'AndreWesleyPS';
addon.version = '1.4.1';
addon.desc = 'Smooth camera on the right stick, like FFXIV (/softcam).';

--[[
O jogo continua lendo o analogico. Enquanto ele esta empurrado (e um instante depois, deslizando), o addon
escreve o lugar da camera em volta do ponto que ela olha: angulo proprio, com aceleracao e freio, e mais
inclinacao para cima e para baixo. Desligado (/softcam off), nada e escrito: a camera e a do jogo.
A camera fica em +0x50 da cena; o lugar dela em +0x44 e o ponto olhado em +0x50 (x, altura, y; altura para
baixo e positiva).
]]

require('common');
local ffi = require('ffi');
local view = require('window');

-- Um ajuste so para o computador, e nao um por personagem: config\addons\softcam\options.lua.
local config = {
    on = true,
    speed = 150,       -- graus por segundo para os lados, no fim do analogico
    tilt = 100,        -- graus por segundo para cima e para baixo
    smooth = 1.0,      -- 0 = sem deslizar; 1 = normal; 2 = bem macia
    keep = true,       -- guarda a inclinacao escolhida ao andar
    invertx = false,
    inverty = false,
};
local KEYS = { 'on', 'speed', 'tilt', 'smooth', 'keep', 'invertx', 'inverty' };

local function folder()
    return (AshitaCore:GetInstallPath():gsub('[\\/]+$', '')) .. '\\config\\addons\\softcam\\';
end

local function load_options()
    local chunk = loadfile(folder() .. 'options.lua');
    if not chunk then return; end
    setfenv(chunk, {});
    local ok, saved = pcall(chunk);
    if not ok or type(saved) ~= 'table' then return; end
    for _, key in ipairs(KEYS) do
        if type(saved[key]) == type(config[key]) then config[key] = saved[key]; end
    end
end

local DEAD, BUTTON_L1 = 0.2, 0x0100;
local LOWEST, HIGHEST = -60, 80; -- graus: negativo = olhando para cima
-- Sentido fixo: analogico para cima olha para cima. Inverter e escolha da pessoa (invertx, inverty).
local SIGN_X, SIGN_Y = 1, -1;
local DEG = 180 / math.pi;

local stick = { x = 0, y = 0, at = 0 };
local state = { active = false, vx = 0, vy = 0, yaw = 0, el = 0, held = nil, full = nil };
local last = { camera = 0, look = nil, clock = nil };
local foreign_until = 0; -- outro addon esta segurando a camera
local seen = { low = 0, high = 0, fought = 0, height = 0, views = {} };
local view_at = nil;

local function say(message) print(('[softcam] %s'):format(message)); end

local function save_options()
    pcall(ashita.fs.create_dir, folder());
    local file = io.open(folder() .. 'options.lua', 'w');
    if not file then say('The options could not be saved.'); return; end
    file:write('return {\n');
    for _, key in ipairs(KEYS) do file:write(('    %s = %s,\n'):format(key, tostring(config[key]))); end
    file:write('};\n');
    file:close();
end

-- Memoria -----------------------------------------------------------------------------------------

local scene = nil;

local function camera_at()
    local memory = ashita.memory;
    if scene == nil then
        local site = memory.find('FFXiMain.dll', 0, 'A1????????8A480984C97514', 0, 0);
        scene = site ~= 0 and memory.read_uint32(site + 1) or 0;
    end
    if scene == 0 then return 0; end
    local game = memory.read_uint32(scene);
    return game ~= 0 and memory.read_uint32(game + 0x50) or 0;
end

local function read3(at)
    local v = {};
    for i = 1, 3 do
        v[i] = ashita.memory.read_float(at + (i - 1) * 4);
        if v[i] ~= v[i] or math.abs(v[i]) > 100000 then return nil; end
    end
    return v;
end

local function place(camera, look, yaw, el, r)
    local flat = r * math.cos(el / DEG);
    local eye = {
        look[1] + flat * math.cos(yaw / DEG),
        look[2] - r * math.sin(el / DEG),
        look[3] + flat * math.sin(yaw / DEG),
    };
    for i = 1, 3 do
        ashita.memory.unprotect(camera + 0x44 + (i - 1) * 4, 4);
        ashita.memory.write_float(camera + 0x44 + (i - 1) * 4, eye[i]);
    end
end

-- Analogico ---------------------------------------------------------------------------------------

ashita.events.register('xinput_state', 'softcam_stick', function(e)
    if e.state == nil then stick.x, stick.y = 0, 0; return; end
    stick.at = os.clock();
    local bytes = ffi.cast('uint8_t*', e.state);
    local buttons = ffi.cast('uint16_t*', bytes + 4)[0];
    local x = ffi.cast('int16_t*', bytes + 12)[0] / 32767;
    local y = ffi.cast('int16_t*', bytes + 14)[0] / 32767;
    -- L1 + analogico para cima/baixo e o zoom.
    if math.floor(buttons / BUTTON_L1) % 2 == 1 then y = 0; end
    stick.x, stick.y = x, y;
end);

-- O Journal avisa quando esta usando o analogico direito (mapa, texto).
ashita.events.register('plugin_event', 'softcam_hold', function(e)
    if e.name == 'camera_hold' then foreign_until = os.clock() + 0.2; end
end);

-- De 0 a 1, com zona morta redonda e curva: toque leve anda devagar.
local function shaped()
    -- Controle desligado com o analogico empurrado: sem leitura nova, ele conta como solto.
    if os.clock() - stick.at > 0.5 then return 0, 0; end
    local far = math.sqrt(stick.x ^ 2 + stick.y ^ 2);
    if far <= DEAD then return 0, 0; end
    local push = math.min(1, (far - DEAD) / (1 - DEAD)) ^ 1.6;
    return stick.x / far * push, stick.y / far * push;
end

local function toward(now, goal, passed)
    local tau = (math.abs(goal) > math.abs(now) and 0.10 or 0.09) * config.smooth;
    if tau <= 0.001 then return goal; end
    return now + (goal - now) * (1 - math.exp(-passed / tau));
end

-- Cutscene, conversa com NPC ou a interface do jogo escondida (os mesmos sinais do mainmenu e do XIUI).
local event_flag, hud_flag = nil, nil;

local function in_event()
    local memory = ashita.memory;
    if event_flag == nil then
        event_flag = memory.find('FFXiMain.dll', 0,
            'A0????????84C0741AA1????????85C0741166A1????????663B05????????0F94C0C3', 0, 0) or 0;
        hud_flag = memory.find('FFXiMain.dll', 0, '8B4424046A016A0050B9????????E8????????F6D81BC040C3', 0, 0) or 0;
    end
    if event_flag ~= 0 then
        local at = memory.read_uint32(event_flag + 1);
        if at ~= 0 and memory.read_uint8(at) == 1 then return true; end
    end
    if hud_flag ~= 0 then
        local at = memory.read_uint32(hud_flag + 10);
        if at ~= 0 and memory.read_uint8(at + 0xB4) == 1 then return true; end
    end
    return false;
end

-- Primeira pessoa: o olho fica na cabeca do personagem, ou o jogo olha um ponto longe dele. Ai a camera
-- e toda do jogo.
local function first_person(eye, look, entity, me)
    local x, y, ground = entity:GetLocalPositionX(me), entity:GetLocalPositionY(me), entity:GetLocalPositionZ(me);
    local eye_flat = math.sqrt((eye[1] - x) ^ 2 + (eye[3] - y) ^ 2);
    local look_flat = math.sqrt((look[1] - x) ^ 2 + (look[3] - y) ^ 2);
    seen.eye_flat, seen.look_flat, seen.eye_up = eye_flat, look_flat, ground - eye[2];
    return (eye_flat < 0.6 and ground - eye[2] < 3) or look_flat > 2.5;
end

-- Quadro ------------------------------------------------------------------------------------------

local function turn(a)
    return (a + 180) % 360 - 180;
end

-- reset: o jogo ficou com a camera por um tempo (cena, zona, primeira pessoa, mapa). A inclinacao escolhida fica.
-- forget: desligou, tirou o "Keep tilt" ou trocou de personagem.
local function reset()
    state.active, state.vx, state.vy, state.wrote = false, 0, 0, nil;
end

local function forget()
    reset();
    state.held, state.full, state.short = nil, nil, nil;
end

local function changed()
    if config.on and config.keep then reset(); else forget(); end
    save_options();
end

local function frame()
    local clock = os.clock();
    local passed = math.max(0, math.min(0.05, clock - (last.clock or clock)));
    last.clock = clock;

    if not config.on then return; end

    local memory = AshitaCore:GetMemoryManager();
    local me = memory:GetParty():GetMemberTargetIndex(0);
    local who = memory:GetParty():GetMemberServerId(0);
    if who ~= 0 and who ~= last.who then
        if last.who then forget(); end
        last.who = who;
    end
    local entity = memory:GetEntity();
    local camera = camera_at();

    -- Sem camera, sem personagem ou numa cena da historia: e do jogo.
    if camera == 0 or me == 0 or entity:GetStatus(me) == 4 or in_event() or clock < foreign_until then
        reset();
        return;
    end

    local eye, look = read3(camera + 0x44), read3(camera + 0x50);
    if not eye or not look then reset(); return; end

    local off = { eye[1] - look[1], eye[2] - look[2], eye[3] - look[3] };
    local r = math.sqrt(off[1] ^ 2 + off[2] ^ 2 + off[3] ^ 2);

    seen.r = r;
    seen.first = first_person(eye, look, entity, me);

    -- Primeira pessoa ou camera longe demais.
    if seen.first or r < 1 or r > 60 then reset(); return; end

    if camera ~= last.camera or (last.look and math.abs(look[1] - last.look[1]) + math.abs(look[3] - last.look[3]) > 10) then
        reset();
    end
    last.camera, last.look = camera, look;

    local yaw = math.atan2(off[3], off[1]) * DEG;
    local el = math.asin(math.max(-1, math.min(1, -off[2] / r))) * DEG;
    local x, y = shaped();
    local pushed = x ~= 0 or y ~= 0;

    if pushed and not state.active then
        state.active, state.yaw, state.el = true, yaw, state.held or el;
    end

    local height = entity:GetLocalPositionZ(me) - 0.25 - look[2]; -- do chao ate o ponto olhado

    if state.active then
        local gx = x * config.speed * SIGN_X * (config.invertx and -1 or 1);
        local gy = y * config.tilt * SIGN_Y * (config.inverty and -1 or 1);
        state.vx, state.vy = toward(state.vx, gx, passed), toward(state.vy, gy, passed);

        -- O jogo nao deixou chegar onde foi pedido: nao acumular alem dali.
        if state.wrote and math.abs(state.wrote - el) > 8 then
            seen.fought = seen.fought + 1;
            state.el = math.max(el - 8, math.min(el + 8, state.el));
        end

        state.yaw = turn(state.yaw + state.vx * passed);
        state.el = math.max(LOWEST, math.min(HIGHEST, state.el + state.vy * passed));

        if config.keep then state.held = state.el; end

        if not pushed and math.abs(state.vx) < 1 and math.abs(state.vy) < 1 then
            state.active, state.vx, state.vy = false, 0, 0;
        end
    end

    if not state.active and state.held == nil then
        state.wrote, state.full = nil, nil;
        return;
    end

    local angle = state.active and state.el or state.held;

    -- A distancia e a do jogo (e do /vc); so encurta para nao entrar no chao ao olhar para cima.
    if state.full == nil or r > state.full or not state.short then state.full = r; end

    local far = state.full;
    state.short = false;
    if angle < 0 and height > 0.2 then
        local most = math.max(1.4, height / math.sin(-angle / DEG));
        if most < far then far, state.short = most, true; end
    end

    place(camera, look, state.active and state.yaw or yaw, angle, far);
    state.wrote = angle;

    seen.low, seen.high = math.min(seen.low, el), math.max(seen.high, el);
    seen.height = height;
end

-- So a pedido (/softcam log): o que se viu nesta sessao, para achar defeito.
local function note()
    local path = folder();
    pcall(function()
        ashita.fs.create_dir(path);
        local file = io.open(path .. 'softcam-log.txt', 'w');
        if not file then return; end
        file:write(('el %.1f..%.1f fought %d height %.2f\n'):format(
            seen.low, seen.high, seen.fought, seen.height));
        file:write(('now r %.2f eye_flat %.2f look_flat %.2f eye_up %.2f first %s\n'):format(
            seen.r or -1, seen.eye_flat or -1, seen.look_flat or -1, seen.eye_up or -1, tostring(seen.first)));
        -- O que se viu depois de cada R3 (troca de vista).
        for _, line in ipairs(seen.views) do file:write(line, '\n'); end
        file:close();
    end);
end

-- Janela de opcoes (window.lua): D-pad escolhe e muda, Cross liga e desliga, Circle fecha -------

local OPTIONS = {
    { key = 'on', name = 'Smooth camera', about = 'Off: the camera of the game, as before.' },
    { key = 'speed', name = 'Turn speed', about = 'How fast it turns left and right.', low = 60, high = 300, step = 15 },
    { key = 'tilt', name = 'Tilt speed', about = 'How fast it looks up and down.', low = 40, high = 200, step = 10 },
    { key = 'smooth', name = 'Smoothness', about = 'How long it takes to start and to stop.', low = 0, high = 3, step = 0.25 },
    { key = 'keep', name = 'Keep tilt', about = 'The height you chose stays while you walk.' },
    { key = 'invertx', name = 'Invert left / right', about = 'Swaps the sides of the right stick.' },
    { key = 'inverty', name = 'Invert up / down', about = 'Swaps up and down of the right stick.' },
};
local window, row, opened = false, 1, 0;
local UP, DOWN, LEFT, RIGHT, CROSS, CIRCLE = 0, 1, 2, 3, 12, 13;
local ours = {};

local function change(i, step)
    local o = OPTIONS[i];
    if o.step then
        config[o.key] = math.max(o.low, math.min(o.high, config[o.key] + step * o.step));
    else
        config[o.key] = not config[o.key];
    end
    changed();
end

-- Enquanto a janela esta aberta ela avisa os outros addons (o pulo, o mapa). '1s' = botoes ocupados, mas o menu
-- do Start pode abrir por cima. So um '1' exato (outra janela) fecha esta.
local told_at, telling, raised_at = 0, false, -1;

-- O terceiro numero do RaiseEvent e o tamanho do recado: com 1, o '1s' chegava como '1' e a janela se fechava.
local function raise(open)
    local data = open and '1s' or '0';
    telling, raised_at = true, os.clock();
    pcall(function()
        AshitaCore:GetPluginManager():RaiseEvent('xiui_menu_open', data, #data);
    end);
    telling = false;
end

-- quiet: outra janela tomou o lugar; dizer "fechado" apagaria o aviso dela.
local function shut(quiet)
    if not window then return; end
    window = false;
    if not quiet then raise(false); end
end

local function show()
    if in_event() then return; end
    window, opened, told_at = true, os.clock(), os.clock();
    raise(true);
end

-- Outro menu aberto (Start, XIUI): a janela fecha, para o D-pad nao mover os dois.
ashita.events.register('plugin_event', 'softcam_menu', function(e)
    -- O proprio aviso nao conta, nem que chegue cortado ou um quadro depois.
    if telling or os.clock() - raised_at < 0.1 then return; end
    if e.name == 'xiui_menu_open' and (tostring(e.data):gsub('%z+$', '')) == '1' and os.clock() - opened > 0.5 then
        shut(true);
    end
end);

ashita.events.register('xinput_button', 'softcam_button', function(e)
    local b = e.button;
    if e.state == 0 then
        if ours[b] then ours[b], e.blocked = nil, true; end
        return;
    end
    -- R3 troca a vista do jogo: anota o que se ve logo depois.
    if b == 7 then view_at = os.clock() + 1.5; end
    if not window or e.blocked then return; end
    -- Comecou uma cena ou conversa: os botoes sao do jogo.
    if in_event() then shut(); return; end
    if b == UP then row = (row - 2) % #OPTIONS + 1;
    elseif b == DOWN then row = row % #OPTIONS + 1;
    elseif b == LEFT and OPTIONS[row].step then change(row, -1);
    elseif b == RIGHT and OPTIONS[row].step then change(row, 1);
    elseif b == CROSS then
        if not OPTIONS[row].step then change(row, 1); end
    elseif b == CIRCLE then shut();
    elseif b ~= LEFT and b ~= RIGHT then return; end
    ours[b], e.blocked = true, true;
end);

local pick = {
    row = function(i) row = i; end,
    change = change,
};

local function draw()
    if not window then return; end
    local rows = {};
    for i, o in ipairs(OPTIONS) do
        local value = config[o.key];
        rows[i] = { name = o.name, about = o.about };
        if o.step then
            rows[i].part = (value - o.low) / (o.high - o.low);
            rows[i].value = ('%g'):format(value);
        else
            rows[i].value = value and 'On' or 'Off';
        end
    end
    view.Draw(rows, row, pick);
end

ashita.events.register('load', 'softcam_load', function()
    load_options();
    local ok, why = pcall(view.Load);
    if not ok then say('The fonts could not be loaded: ' .. tostring(why)); end
end);

ashita.events.register('d3d_present', 'softcam_frame', function()
    frame();
    if window then
        if in_event() then
            shut();
        elseif os.clock() - told_at > 0.4 then
            told_at = os.clock();
            raise(true);
        end
    end
    draw();
    if view_at and os.clock() > view_at then
        view_at = nil;
        if #seen.views >= 12 then table.remove(seen.views, 1); end
        seen.views[#seen.views + 1] = ('R3: r %.2f eye_flat %.2f look_flat %.2f eye_up %.2f first %s'):format(
            seen.r or -1, seen.eye_flat or -1, seen.look_flat or -1, seen.eye_up or -1, tostring(seen.first));
    end
end);

ashita.events.register('unload', 'softcam_unload', function()
    shut();
end);

ashita.events.register('command', 'softcam_command', function(e)
    local args = e.command:args();
    if #args == 0 or args[1] ~= '/softcam' then return; end
    e.blocked = true;
    local action, value = args[2] and args[2]:lower(), tonumber(args[3]);

    if action == nil or action == 'ui' then
        if window then shut(); else show(); end
        return;
    elseif action == 'log' then
        note();
        say('Log written to config\\addons\\softcam\\softcam-log.txt');
        return;
    elseif action == 'on' or action == 'off' then
        config.on = action == 'on';
    elseif action == 'speed' and value then
        config.speed = math.max(40, math.min(360, value));
    elseif action == 'tilt' and value then
        config.tilt = math.max(30, math.min(240, value));
    elseif action == 'smooth' and value then
        config.smooth = math.max(0, math.min(3, value));
    elseif action == 'keep' then
        config.keep = not config.keep;
    elseif action == 'invertx' then
        config.invertx = not config.invertx;
    elseif action == 'inverty' then
        config.inverty = not config.inverty;
    elseif action ~= 'status' then
        say('/softcam (options) | on | off | speed 150 | tilt 100 | smooth 1 | keep | invertx | inverty | status | log');
        return;
    end

    if action ~= 'status' then changed(); end
    say(('%s; speed %g, tilt %g, smooth %g, keep %s, invert x %s, invert y %s'):format(
        config.on and 'On' or 'Off (game camera)', config.speed, config.tilt, config.smooth,
        config.keep and 'on' or 'off', config.invertx and 'on' or 'off', config.inverty and 'on' or 'off'));
end);
