-- Curva Jota: chuva online (CSP). Desenha a chuva para quem NÃO tem o módulo Rain FX no CSP.
--
-- Por que existe: o servidor manda o clima (ex.: sol_36_heavy_rain com chuva 0,75), mas quem roda um CSP sem Rain FX
-- recebe só o céu; a chuva e a pista molhada ficam em 0%. Este script vem do servidor ([SCRIPT_...] nas opções extras
-- do CSP), roda em todo PC sem instalar nada e desenha:
--   1) gotas caindo em volta da câmera (presas ao mundo, com vento e rastro conforme a velocidade de quem olha);
--   2) gotas mais claras na frente dos faróis acesos de cada carro perto da câmera;
--   3) spray de água atrás das rodas dos carros rápidos;
--   4) som de chuva (opcional: só se a seção tiver 'som = <link de .wav>' e o CSP deixar baixar).
-- Quem TEM Rain FX já vê a chuva do próprio CSP: aí o script não desenha gotas (só o spray, se 'spraySempre = 1').
-- A intensidade vem do clima que o servidor manda (tipo do clima e a chuva do preset); nada aqui muda a física.
-- Escrito do zero pela Curva Jota. Ajustes na seção [SCRIPT_...] do servidor (valores abaixo são o padrão).

local cfg = ac.configValues({
  forcar = -1,          -- -1 = segue o clima do servidor; 0 a 1 = chuva fixa (para teste)
  multiplicador = 1,    -- escala a intensidade que vem do clima
  comRainFx = 0,        -- 1 = desenha gotas mesmo para quem tem Rain FX (normalmente 0)
  maxGotas = 2600,      -- gotas com intensidade 1 (o número cai junto com a intensidade)
  caixa = 34,           -- lado (m) do bloco de chuva em volta da câmera
  altura = 16,          -- altura (m) do bloco de chuva
  queda = 9.5,          -- velocidade de queda (m/s)
  comprimento = 0.55,   -- comprimento mínimo do risco da gota (m)
  rastro = 0.028,       -- quanto a velocidade relativa estica o risco (s)
  espessura = 0.0045,   -- meia largura do risco (m)
  brilhoDia = 0.55,     -- brilho das gotas com sol alto
  brilhoNoite = 0.10,   -- brilho das gotas à noite (sem farol)
  alfa = 0.32,          -- transparência das gotas
  farol = 1,            -- 1 = gotas acesas na frente dos faróis
  farolAlcance = 45,    -- metros
  farolBrilho = 0.9,
  spray = 1,            -- 1 = spray atrás das rodas
  sprayKmh = 45,
  sprayDistancia = 180, -- só carros até esta distância da câmera
  spraySempre = 0,
  vento = 1,            -- 1 = o vento do servidor inclina a chuva
  som = '',             -- link de um .wav de chuva em loop (vazio = sem som)
  somVolume = 0.6,
  log = 1,
})

local function log(...)
  if cfg.log ~= 1 then return end
  local t = {}
  for i = 1, select('#', ...) do t[#t + 1] = tostring(select(i, ...)) end
  pcall(ac.log, '[CJ_CHUVA] ' .. table.concat(t, ' '))
end
local errCount = 0
local traceback = (debug and debug.traceback) or function(e) return e end
local function safe(where, fn, ...)
  local args, n = { ... }, select('#', ...)
  local ok, err = xpcall(function() return fn((table.unpack or unpack)(args, 1, n)) end, traceback)
  if not ok then
    errCount = errCount + 1
    if errCount <= 15 then log('ERRO em ' .. where .. ':', (tostring(err):gsub('\n%s*', ' | '):sub(1, 600))) end
  end
  return ok, err
end

local function clamp(x, a, b) return x < a and a or (x > b and b or x) end
local function lerp(a, b, t) return a + (b - a) * t end

-- ------------------------------------------------------------------ quanto chove
-- Chuva por tipo de clima (escala do Rain FX: 0,5 = chuva forte de verdade).
local CHUVA_TIPO = {}
local function tipo(nome, v)
  local ok, id = pcall(function() return ac.WeatherType[nome] end)
  if ok and id ~= nil then CHUVA_TIPO[id] = v end
end
tipo('LightDrizzle', 0.06) tipo('Drizzle', 0.10) tipo('HeavyDrizzle', 0.15)
tipo('LightRain', 0.22) tipo('Rain', 0.38) tipo('HeavyRain', 0.60)
tipo('LightThunderstorm', 0.35) tipo('Thunderstorm', 0.55) tipo('HeavyThunderstorm', 0.75)
tipo('LightSleet', 0.20) tipo('Sleet', 0.32) tipo('HeavySleet', 0.45)
tipo('Hurricane', 0.85)

-- O CSP com Rain FX já desenha a chuva e põe a intensidade em sim.rainIntensity. Sem Rain FX ela fica 0 (é o caso do
-- HUD mostrando "Chuva forte" com "chuva 0%"). Por isso: se o próprio CSP já está chovendo, o script não desenha gotas.
local function cspJaChove(sim)
  local v = 0
  pcall(function() v = sim.rainIntensity or 0 end)
  return v > 0.02
end

local function alvoChuva(sim)
  if cfg.forcar >= 0 then return clamp(cfg.forcar, 0, 1) end
  local v = 0
  local wc
  pcall(function() wc = sim.weatherConditions end)
  if wc ~= nil then
    pcall(function() v = math.max(v, wc.rainIntensity or 0) end)
    pcall(function()
      local a = CHUVA_TIPO[wc.currentType] or 0
      local b = CHUVA_TIPO[wc.upcomingType] or 0
      v = math.max(v, lerp(a, b, clamp(wc.transition or 0, 0, 1)))
    end)
  end
  pcall(function()
    if v == 0 and sim.weatherType ~= nil then v = CHUVA_TIPO[sim.weatherType] or 0 end
  end)
  return clamp(v * cfg.multiplicador, 0, 1)
end

-- ------------------------------------------------------------------ luz do ambiente
local function luzDoDia(sim)
  local alto = nil
  pcall(function()
    local ang = ac.getSunAngle()   -- graus a partir do zênite (90 = horizonte)
    if ang ~= nil then alto = 1 - clamp((ang - 70) / 26, 0, 1) end
  end)
  if alto == nil then
    local h = 12
    pcall(function() h = (sim.timeHours or 12) + (sim.timeMinutes or 0) / 60 end)
    alto = clamp(math.min(h - 5.8, 19.2 - h) / 1.4, 0, 1)
  end
  return alto
end

-- ------------------------------------------------------------------ gotas
local N = math.floor(clamp(cfg.maxGotas, 100, 8000))
local GX, GZ, GH, GL = {}, {}, {}, {}
do
  local seed = 12345
  local function rnd() seed = (seed * 1103515245 + 12345) % 2147483648 return seed / 2147483648 end
  for i = 1, N do
    GX[i] = rnd() * cfg.caixa
    GZ[i] = rnd() * cfg.caixa
    GH[i] = rnd() * cfg.altura
    GL[i] = 0.75 + rnd() * 0.5
  end
end

local chuva = 0          -- intensidade atual (suavizada)
local tempo = 0
local camAnt = nil
local camVel = vec3()
local ventoVel = vec3()
local desenhar = false
local brilho = 0.3

local p0, p1, d, lado, toCam, tmp = vec3(), vec3(), vec3(), vec3(), vec3(), vec3()
local q1, q2, q3, q4 = vec3(), vec3(), vec3(), vec3()

-- carros com farol aceso perto da câmera (atualizado no update)
local farois = {}

local function dentroDoCarro(car, x, y, z)
  -- caixa do carro (para não chover dentro do cockpit)
  local rx, ry, rz = x - car.position.x, y - car.position.y, z - car.position.z
  local lx = rx * car.side.x + ry * car.side.y + rz * car.side.z
  local ly = rx * car.up.x + ry * car.up.y + rz * car.up.z
  local lz = rx * car.look.x + ry * car.look.y + rz * car.look.z
  return math.abs(lx) < 1.05 and ly > -0.6 and ly < 1.7 and math.abs(lz) < 2.4
end

local function desenharGotas()
  local sim = ac.getSim()
  local cam = sim.cameraPosition
  local qtd = math.floor(N * clamp(chuva / 0.6, 0, 1))
  if qtd < 1 then return end
  local S, H = cfg.caixa, cfg.altura
  local bx, bz = cam.x - S * 0.5, cam.z - S * 0.5
  local by = cam.y - H * 0.4
  local queda = cfg.queda
  local vx, vz = ventoVel.x, ventoVel.z
  -- direção do risco: velocidade da gota relativa à câmera
  d:set(vx - camVel.x, -queda - camVel.y, vz - camVel.z)
  local rel = #d
  local len = math.max(cfg.comprimento, rel * cfg.rastro)
  d:scale(1 / math.max(rel, 0.001))
  local w = cfg.espessura

  local carroCam = nil
  pcall(function()
    local idx = sim.focusedCar or 0
    local mode = sim.cameraMode
    if idx >= 0 and (mode == ac.CameraMode.Cockpit or mode == ac.CameraMode.Car or mode == ac.CameraMode.Drivable) then
      carroCam = ac.getCar(idx)
    end
  end)

  render.setBlendMode(render.BlendMode.AlphaBlend)
  render.setCullMode(render.CullMode.None)
  render.setDepthMode(render.DepthMode.ReadOnlyLessEqual)

  local a = cfg.alfa * clamp(0.55 + chuva, 0.55, 1.2)
  local temFarol = #farois > 0
  local lit = {}
  render.glSetColor(rgbm(brilho, brilho, brilho * 1.05, a))
  render.glBegin(render.GLPrimitiveType.Quads)
  local t = tempo
  for i = 1, qtd do
    local x = bx + ((GX[i] + vx * t - bx) % S)
    local z = bz + ((GZ[i] + vz * t - bz) % S)
    local y = by + ((GH[i] - queda * t - by) % H)
    if not (carroCam and dentroDoCarro(carroCam, x, y, z)) then
      if temFarol and #lit < 900 then
        for k = 1, #farois do
          local f = farois[k]
          local rx, ry, rz = x - f.x, y - f.y, z - f.z
          local fw = rx * f.lx + ry * f.ly + rz * f.lz
          if fw > 1 and fw < cfg.farolAlcance then
            local lat2 = rx * rx + ry * ry + rz * rz - fw * fw
            local abre = 0.9 + fw * 0.22
            if lat2 < abre * abre then lit[#lit + 1] = i break end
          end
        end
      end
      p0:set(x, y, z)
      p1:set(x + d.x * len * GL[i], y + d.y * len * GL[i], z + d.z * len * GL[i])
      toCam:set(cam.x - x, cam.y - y, cam.z - z)
      lado:setCrossNormalized(d, toCam):scale(w)
      q1:set(p0):add(lado) q2:set(p0):sub(lado) q3:set(p1):sub(lado) q4:set(p1):add(lado)
      render.glVertex(q1) render.glVertex(q2) render.glVertex(q3) render.glVertex(q4)
    end
  end
  render.glEnd()

  if #lit > 0 then
    local b = cfg.farolBrilho
    render.setBlendMode(render.BlendMode.BlendAdd)
    render.glSetColor(rgbm(b, b * 0.97, b * 0.9, a * 0.8))
    render.glBegin(render.GLPrimitiveType.Quads)
    for n = 1, #lit do
      local i = lit[n]
      local x = bx + ((GX[i] + vx * t - bx) % S)
      local z = bz + ((GZ[i] + vz * t - bz) % S)
      local y = by + ((GH[i] - queda * t - by) % H)
      p0:set(x, y, z)
      p1:set(x + d.x * len * GL[i], y + d.y * len * GL[i], z + d.z * len * GL[i])
      toCam:set(cam.x - x, cam.y - y, cam.z - z)
      lado:setCrossNormalized(d, toCam):scale(w)
      q1:set(p0):add(lado) q2:set(p0):sub(lado) q3:set(p1):sub(lado) q4:set(p1):add(lado)
      render.glVertex(q1) render.glVertex(q2) render.glVertex(q3) render.glVertex(q4)
    end
    render.glEnd()
  end

  render.setBlendMode(render.BlendMode.AlphaBlend)
  render.setDepthMode(render.DepthMode.Normal)
end

-- ------------------------------------------------------------------ spray
local spray = nil
pcall(function()
  spray = ac.Particles.Smoke({ color = rgbm(0.75, 0.77, 0.8, 0.22), colorConsistency = 0.2, thickness = 0.5,
    life = 1.1, size = 0.35, spreadK = 1.4, growK = 2.2, targetYVelocity = -0.3,
    flags = ac.Particles.SmokeFlags.FadeIn })
end)

local function fazerSpray(sim, dt)
  if spray == nil or chuva < 0.08 then return end
  local cam = sim.cameraPosition
  for i = 0, sim.carsCount - 1 do
    local car = ac.getCar(i)
    if car ~= nil and car.isConnected ~= false and car.speedKmh > cfg.sprayKmh then
      if car.position:distanceSquared(cam) < cfg.sprayDistancia * cfg.sprayDistancia then
        local k = clamp((car.speedKmh - cfg.sprayKmh) / 120, 0, 1) * clamp(chuva / 0.45, 0, 1)
        for r = 2, 3 do
          local wh = car.wheels[r]
          if wh ~= nil then
            tmp:set(wh.position):addScaled(car.look, -0.45):addScaled(car.up, -0.15)
            local vel = car.velocity * 0.35 + car.up * 1.2
            spray:emit(tmp, vel, k * 0.9)
          end
        end
      end
    end
  end
end

-- ------------------------------------------------------------------ som
local somEv = nil
local somPedido = false
local function prepararSom()
  if somPedido or cfg.som == nil or cfg.som == '' then return end
  somPedido = true
  pcall(function()
    web.get(cfg.som, function(err, resp)
      if err or not resp or not resp.body then log('som: falhou ao baixar', err) return end
      local arq = ac.getFolder(ac.FolderID.ScriptOrigin) .. '/cj_chuva.wav'
      local ok = pcall(io.save, arq, resp.body)
      if not ok then log('som: não salvou') return end
      somEv = ac.AudioEvent.fromFile({ filename = arq, use3D = false, loop = true }, true)
      if somEv then somEv.volume = 0 somEv:start() end
      log('som pronto')
    end)
  end)
end

-- ------------------------------------------------------------------ ciclo
local logT = 0
local avisado = false

function script.update(dt)
  safe('update', function()
    local sim = ac.getSim()
    tempo = tempo + dt
    local alvo = alvoChuva(sim)
    chuva = chuva + (alvo - chuva) * clamp(dt * 0.25, 0, 1)

    local rainFx = cspJaChove(sim)
    desenhar = chuva > 0.01 and (cfg.comRainFx == 1 or not rainFx)
    if not avisado then
      avisado = true
      log('carregado; CSP já chove:', rainFx and 'sim' or 'não', '| gotas máx', N)
    end

    -- câmera e vento
    local cam = sim.cameraPosition
    if camAnt ~= nil and dt > 0 then
      tmp:set(cam):sub(camAnt):scale(1 / dt)
      if #tmp > 120 then tmp:set(0, 0, 0) end -- troca de câmera
      camVel:set(lerp(camVel.x, tmp.x, 0.3), lerp(camVel.y, tmp.y, 0.3), lerp(camVel.z, tmp.z, 0.3))
      camAnt:set(cam)
    else
      camAnt = vec3():set(cam)
    end
    if cfg.vento == 1 then
      pcall(function()
        local ms = (sim.windSpeedKmh or 0) / 3.6
        local rad = math.rad(sim.windDirectionDeg or 0)
        ventoVel:set(math.sin(rad) * ms * 0.6, 0, math.cos(rad) * ms * 0.6)
      end)
    end

    -- brilho: sol, nuvem de chuva escurece
    local dia = luzDoDia(sim)
    brilho = lerp(cfg.brilhoNoite, cfg.brilhoDia * (1 - chuva * 0.35), dia)

    -- faróis acesos perto da câmera
    for k = #farois, 1, -1 do farois[k] = nil end
    if desenhar and cfg.farol == 1 and dia < 0.8 then
      for i = 0, sim.carsCount - 1 do
        local car = ac.getCar(i)
        if car ~= nil and car.headlightsActive and car.position:distanceSquared(cam) < 60 * 60 and #farois < 6 then
          farois[#farois + 1] = { x = car.position.x + car.look.x * 1.9, y = car.position.y + 0.6 + car.look.y * 1.9,
            z = car.position.z + car.look.z * 1.9, lx = car.look.x, ly = car.look.y, lz = car.look.z }
        end
      end
    end

    if cfg.spray == 1 and (not rainFx or cfg.spraySempre == 1 or cfg.comRainFx == 1) then fazerSpray(sim, dt) end

    if cfg.som ~= '' then
      if chuva > 0.02 then prepararSom() end
      if somEv then pcall(function() somEv.volume = clamp(chuva / 0.5, 0, 1) * cfg.somVolume end) end
    end

    logT = logT + dt
    if logT > 30 then
      logT = 0
      log(string.format('chuva %.2f (alvo %.2f) desenhando %s brilho %.2f', chuva, alvo, tostring(desenhar), brilho))
    end
  end)
end

function script.draw3D()
  if not desenhar then return end
  safe('draw3D', desenharGotas)
end
