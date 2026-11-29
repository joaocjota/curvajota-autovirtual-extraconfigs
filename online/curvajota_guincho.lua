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
  velParado = 2.0,        -- km/h: abaixo disso o guincho conta como parado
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

-- base da plataforma: converte pontos do espaço da plataforma (nó Tow_Truck_bed) para o mundo e de volta.
-- Calculada pela transformação visual do carro (bodyTransform) + pivô e inclinação medidos no kn5/ksanim,
-- assim não depende de achar o nó (carro remoto longe usa LOD sem o nó).
local PIVO_Y = 0.8841
local PIVO_Z_REPOUSO, PIVO_Z_BAIXADA = -1.6527, -1.6893
local INCL_REPOUSO, INCL_BAIXADA = math.rad(-0.76), math.rad(-6.75)

local function basePlataforma(c)
  local T = c.bodyTransform
  if not T then return nil end
  local baixada = c.extraB == true
  local th = baixada and INCL_BAIXADA or INCL_REPOUSO
  local pz = baixada and PIVO_Z_BAIXADA or PIVO_Z_REPOUSO
  local cs, sn = math.cos(th), math.sin(th)
  local B = { T = T:clone(), Ti = T:inverse() }
  function B.toModel(p) -- rotação em X + pivô
    return vec3(p.x + 0.101, PIVO_Y + p.y * cs - p.z * sn, pz + p.y * sn + p.z * cs)
  end
  function B.toWorld(p) return B.T:transformPoint(B.toModel(p)) end
  function B.toLocal(w)
    local m = B.Ti:transformPoint(w)
    local x, y, z = m.x - 0.101, m.y - PIVO_Y, m.z - pz
    return vec3(x, y * cs + z * sn, -y * sn + z * cs)
  end
  B.pos = B.toWorld(vec3(0, 0, 0))
  return B
end

-- monta os vértices (mundo) e índices: plataforma + rampa até o chão
local function montarMalha(B)
  local w, fz, tz = cfg.largura, cfg.frenteZ, cfg.trasZ
  local fy, ty = cfg.frenteY + 0.01, cfg.trasY + 0.01
  local p = function(x, y, z) return B.toWorld(vec3(x, y, z)) end
  local FL, FR = p(w, fy, fz), p(-w, fy, fz)
  local TL, TR = p(w, ty, tz), p(-w, ty, tz)
  -- ponta da rampa: atrás do fim da plataforma, na horizontal, apoiada no chão
  local tras = B.toWorld(vec3(0, 0, -1)) - B.pos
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

local function criar(g, B)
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
    local v, idx = montarMalha(B)
    local cor = cfg.mostrarContorno == 1 and rgbm(0, 1, 0, 1) or nil
    g.superficie = physics.addTrackSurface(v, idx, cfg.superficie, nil, cor)
    physics.disableCarCollisions(g.idx, true, true)
    g.semColisao = true
    g.pos = B.pos
    g.base = B
    g.pronto = true
  end)
  if ok then
    log('plataforma criada no carro', g.idx, 'baixada =', tostring(ac.getCar(g.idx).extraB), 'em', tostring(B.pos))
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
    local l = g.base.toLocal(c)
    if math.abs(l.x) > cfg.largura or l.z > cfg.frenteZ or l.z < cfg.trasZ then return false end
    local t = (l.z - cfg.trasZ) / (cfg.frenteZ - cfg.trasZ)
    local piso = cfg.trasY + (cfg.frenteY - cfg.trasY) * t
    if math.abs(l.y - piso) > cfg.margemRoda then return false end
  end
  return true
end

local function estado(g, txt, c)
  if g.estado ~= txt then
    g.estado = txt
    log('guincho', g.idx, txt, string.format('vel=%.1f km/h extraB=%s', c.speedKmh, tostring(c.extraB)))
  end
end

local function atualizar(dt)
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
      estado(g, 'eu dirijo o guincho: sem plataforma neste PC', c)
    else
      if g.extra ~= c.extraB then g.extra = c.extraB; g.desdeExtra = 0 end
      g.desdeExtra = g.desdeExtra + dt
      if c.speedKmh < cfg.velParado then g.parado = g.parado + dt else g.parado = 0 end

      local B = basePlataforma(c)
      if g.pronto and B and (B.pos - g.pos):length() > cfg.moveuRefazer then
        desfazer(g, 'guincho andou')
      end
      if g.pronto and g.desdeExtra < 0.1 then desfazer(g, 'plataforma mexendo') end
      if g.pronto then
        estado(g, 'plataforma pronta', c)
      elseif g.parado < cfg.tempoParado then
        estado(g, 'andando', c)
      elseif g.desdeExtra < cfg.tempoAnimacao then
        estado(g, 'parado, esperando a animacao da plataforma', c)
      elseif not B then
        estado(g, 'parado, mas sem bodyTransform', c)
      else
        estado(g, 'parado, criando plataforma', c)
        criar(g, B)
        if not g.pronto then g.parado = -5 end -- não tentar de novo a cada quadro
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

local ultimoErro = nil
function script.update(dt)
  local ok, err = pcall(atualizar, dt)
  if not ok and err ~= ultimoErro then
    ultimoErro = err
    log('ERRO no update:', err)
  end
end
