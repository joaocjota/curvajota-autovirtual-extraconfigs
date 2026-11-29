-- Curva Jota: corrida de subir no guincho (script online do servidor, CSP).
--
-- Um jogador dirige o guincho (por padrão o carro ga_ford_transit_carro). Quando ele
-- para, a rampa e a plataforma viram um pedaço de pista (physics.addTrackSurface) no
-- lugar exato dele, em todos os PCs, e o casco do guincho deixa de colidir com os
-- outros carros. Assim o carro sobe com as rodas, sem atravessar e sem ser ejetado.
-- Quando o guincho volta a andar, a plataforma some e o casco volta a colidir.
--
-- Vence quem ficar primeiro com as 4 rodas na plataforma, parado, pelo tempo
-- configurado. O aviso vai para todo mundo por ac.OnlineEvent.
--
-- Valores ajustáveis na seção [SCRIPT_...] do servidor (chaves em lowerCamelCase).

local cfg = ac.configValues({
  carroGuincho = 'ga_ford_transit_carro', -- pasta do carro que faz o papel de guincho
  noPlataforma = 'Tow_Truck_bed',          -- nó da plataforma no kn5 (anima com o EXTRA_B)
  superficie = 'ROAD',                     -- KEY do surfaces.ini da pista usada na plataforma
  velParado = 1.0,        -- km/h: abaixo disso o guincho conta como parado
  tempoParado = 1.5,      -- s parado antes de criar a plataforma
  tempoAnimacao = 4.5,    -- s de espera depois de mexer no EXTRA_B (animação de 4 s)
  moveuRefazer = 0.25,    -- m: se o guincho andar mais que isso, a plataforma é refeita
  -- plataforma no espaço do nó (medido no kn5 do GA Ford Transit v2.0)
  largura = 0.95,         -- meia largura (m)
  frenteZ = 1.60,         -- z da frente da plataforma (m)
  trasZ = -3.55,          -- z do fim da plataforma (m)
  frenteY = 0.055,        -- altura do piso na frente (m)
  trasY = -0.06,          -- altura do piso no fim (m)
  rampa = 2.4,            -- comprimento da rampa até o chão (m)
  -- vitória
  tempoVitoria = 3.0,     -- s com 4 rodas na plataforma e parado
  velVitoria = 2.0,       -- km/h
  margemRoda = 0.12,      -- m de folga na altura do contato da roda
  umVencedor = 1,         -- 1 = um vencedor por sessão
  -- depuração
  mostrarContorno = 0,    -- 1 = desenha o contorno da plataforma criada
  avisos = 1,             -- 1 = mostra avisos na tela (plataforma pronta, vencedor)
})

local function log(...) ac.log('[CJ_GUINCHO]', ...) end
log('script carregado, guincho =', cfg.carroGuincho)

-- estado por guincho (índice do carro -> tabela)
local guinchos = {}
local procuraHa = 99
local vencedor = nil      -- nome do vencedor da sessão
local meuTempoNaPlat = 0
local avisouSemFisica = false

local function procurarGuinchos()
  local sim = ac.getSim()
  for i = 0, sim.carsCount - 1 do
    if ac.getCarID(i) == cfg.carroGuincho and not guinchos[i] then
      guinchos[i] = { idx = i, parado = 0, desdeExtra = 99, extra = nil, pronto = false }
      log('guincho achado no carro', i, ac.getDriverName(i))
    end
  end
end

local function noDaPlataforma(g)
  if g.no == nil then
    local raiz = ac.findNodes('carRoot:' .. g.idx)
    local n = raiz and raiz:findNodes(cfg.noPlataforma)
    if n and n:size() > 0 then g.no = n else return nil end
  end
  return g.no:getWorldTransformationRaw()
end

-- monta os vértices (mundo) e índices: plataforma + rampa até o chão
local function montarMalha(M)
  local w, fz, tz = cfg.largura, cfg.frenteZ, cfg.trasZ
  local fy, ty = cfg.frenteY + 0.01, cfg.trasY + 0.01
  local p = function(x, y, z) return M:transformPoint(vec3(x, y, z)) end
  local FL, FR = p(w, fy, fz), p(-w, fy, fz)
  local TL, TR = p(w, ty, tz), p(-w, ty, tz)
  -- ponta da rampa: atrás do fim da plataforma, na horizontal, apoiada no chão
  local tras = M:transformVector(vec3(0, 0, -1))
  tras.y = 0
  if tras:length() < 0.01 then tras = vec3(0, 0, -1) end
  tras:normalize():scale(cfg.rampa)
  local function noChao(pt)
    local alvo = pt + tras
    local dist = physics.raycastTrack(alvo + vec3(0, 2, 0), vec3(0, -1, 0), 6)
    if dist >= 0 then alvo.y = alvo.y + 2 - dist - 0.03 else alvo.y = alvo.y - 0.6 end
    return alvo
  end
  local RL, RR = noChao(TL), noChao(TR)
  local v = { FL, FR, TL, TR, RL, RR }
  -- dois lados de cada triângulo, para não depender da ordem dos vértices
  local idx = {
    0, 1, 2, 2, 1, 3,  0, 2, 1, 2, 3, 1,   -- plataforma
    2, 3, 4, 4, 3, 5,  2, 4, 3, 4, 5, 3,   -- rampa
  }
  return v, idx
end

local function desfazer(g, motivo)
  if g.superficie then
    pcall(g.superficie)
    g.superficie = nil
    log('plataforma retirada do carro', g.idx, motivo or '')
  end
  if g.semColisao then
    pcall(physics.disableCarCollisions, g.idx, false, true)
    g.semColisao = false
  end
  g.pronto = false
end

local function criar(g, M)
  desfazer(g, 'refazendo')
  if not physics.allowed() then
    if not avisouSemFisica then
      avisouSemFisica = true
      log('ERRO: physics.allowed() = false; a pista precisa liberar a física de scripts')
      if cfg.avisos == 1 then
        ac.setMessage('Guincho', 'Esta pista não libera física de script: a plataforma não fica sólida.', nil, 8)
      end
    end
    return
  end
  local ok, err = pcall(function()
    local v, idx = montarMalha(M)
    local cor = cfg.mostrarContorno == 1 and rgbm(0, 1, 0, 1) or nil
    g.superficie = physics.addTrackSurface(v, idx, cfg.superficie, nil, cor)
    physics.disableCarCollisions(g.idx, true, true)
    g.semColisao = true
    g.pos = M.position:clone()
    g.Minv = M:inverse()
    g.pronto = true
  end)
  if ok then
    log('plataforma criada no carro', g.idx)
    if cfg.avisos == 1 then ac.setMessage('Guincho parado', 'A plataforma está liberada: suba e pare em cima!', nil, 4) end
  else
    log('ERRO ao criar plataforma:', err)
  end
end

-- vitória: aviso para todos
local eventoVitoria = ac.OnlineEvent({
  ac.StructItem.key('cjGuinchoVence1'),
  tempo = ac.StructItem.int32(),
}, function(sender, msg)
  if vencedor and cfg.umVencedor == 1 then return end
  local nome = sender and ac.getDriverName(sender.index) or '?'
  vencedor = nome
  log('vencedor:', nome, msg.tempo)
  if cfg.avisos == 1 then ac.setMessage('VENCEDOR!', nome .. ' parou em cima do guincho!', nil, 10) end
end)

ac.onSessionStart(function()
  vencedor = nil
  meuTempoNaPlat = 0
end)

local function rodasNaPlataforma(eu, g)
  for i = 0, 3 do
    local c = eu.wheels[i].contactPoint
    local l = g.Minv:transformPoint(c)
    if math.abs(l.x) > cfg.largura or l.z > cfg.frenteZ or l.z < cfg.trasZ then return false end
    local t = (l.z - cfg.trasZ) / (cfg.frenteZ - cfg.trasZ)
    local piso = cfg.trasY + (cfg.frenteY - cfg.trasY) * t
    if math.abs(l.y - piso) > cfg.margemRoda then return false end
  end
  return true
end

function script.update(dt)
  procuraHa = procuraHa + dt
  if procuraHa > 5 then procuraHa = 0; procurarGuinchos() end

  local euSouGuincho = ac.getCarID(0) == cfg.carroGuincho
  local eu = ac.getCar(0)

  for _, g in pairs(guinchos) do
    local c = ac.getCar(g.idx)
    if not c or not c.isConnected or not c.isActive then
      desfazer(g, 'guincho saiu')
    elseif euSouGuincho then
      -- quem dirige o guincho não precisa da plataforma (e ela brigaria com o próprio casco)
      desfazer(g)
    else
      if g.extra ~= c.extraB then g.extra = c.extraB; g.desdeExtra = 0 end
      g.desdeExtra = g.desdeExtra + dt
      if c.speedKmh < cfg.velParado then g.parado = g.parado + dt else g.parado = 0 end

      local M = noDaPlataforma(g)
      if g.pronto and M and (M.position - g.pos):length() > cfg.moveuRefazer then
        desfazer(g, 'guincho andou')
      end
      if g.pronto and g.desdeExtra < 0.1 then desfazer(g, 'plataforma mexendo') end
      if not g.pronto and M and g.parado >= cfg.tempoParado and g.desdeExtra >= cfg.tempoAnimacao then
        criar(g, M)
      end
    end
  end

  -- checagem do meu carro em cima de algum guincho
  if euSouGuincho or not eu or (vencedor and cfg.umVencedor == 1) then return end
  local emCima = false
  for _, g in pairs(guinchos) do
    if g.pronto and rodasNaPlataforma(eu, g) then emCima = true break end
  end
  if emCima and eu.speedKmh < cfg.velVitoria then
    meuTempoNaPlat = meuTempoNaPlat + dt
    if meuTempoNaPlat >= cfg.tempoVitoria then
      -- manda uma vez só; se o servidor recusar (limite de mensagens), tenta de novo no próximo quadro
      if eventoVitoria({ tempo = math.floor(ac.getSim().currentSessionTime) }, true) then
        meuTempoNaPlat = -1e9
      end
    end
  elseif meuTempoNaPlat > 0 then
    meuTempoNaPlat = 0
  end
end
