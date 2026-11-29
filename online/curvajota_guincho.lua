-- Curva Jota: corrida de subir no guincho (script online do servidor, CSP). v3
--
-- Um jogador dirige o guincho (por padrão o carro ga_ford_transit_carro), parado ou ANDANDO.
-- No Assetto a roda só enxerga a pista, nunca outro carro. Por isso:
--   1. o casco do guincho deixa de colidir com os carros (em todos os PCs, inclusive no de quem dirige);
--   2. cada PC simula, só para o PRÓPRIO carro, uma rampa + plataforma virtual presa ao guincho, rodando na
--      thread de física (333 vezes por segundo): se a roda do carro entra na rampa ou na plataforma, o script
--      empurra a roda para cima (mola + amortecedor) e aplica atrito e tração como um pneu simples, tudo em
--      relação à velocidade do guincho. Assim dá para subir com ele andando e ser carregado;
--   3. uma parede virtual na frente da plataforma (cabine) segura o carro.
-- Vence quem ficar primeiro com as 4 rodas na plataforma, quase sem velocidade em relação ao guincho, pelo
-- tempo configurado. O aviso vai para todos por ac.OnlineEvent.
--
-- Valores ajustáveis na seção [SCRIPT_...] do servidor (chaves em lowerCamelCase).

local cfg = ac.configValues({
  carroGuincho = '',      -- opcional: pasta de outro carro para usar como guincho (usa o perfil 'padrao')
  fantasma = 1,           -- 1 = casco do guincho não colide com os carros (necessário para subir)
  -- "pneu" virtual
  mola = 120000,          -- N/m por roda
  amortecedor = 6000,     -- N·s/m por roda
  atrito = 1.0,           -- coeficiente de atrito
  maxPenetra = 0.30,      -- m: abaixo disso a roda não é "pega" pela plataforma
  -- vitória
  tempoVitoria = 3.0,     -- s com 4 rodas na plataforma
  velVitoria = 3.0,       -- km/h de diferença para o guincho
  umVencedor = 1,         -- 1 = um vencedor por sessão
  avisos = 1,
})

local function log(...) ac.log('[CJ_GUINCHO]', ...) end
log('v3.2 carregado, physics.allowed =', tostring(physics.allowed()))

-- ===== perfis por carro-guincho =====
-- Medidas no espaço do modelo do carro (x lateral, y altura, z para frente). A plataforma tem um pivô
-- (x, y, z) e uma inclinação em X (graus, negativo baixa a traseira); a plataforma é descrita no espaço
-- desse pivô: meia largura, z da frente e do fim, altura do piso na frente e no fim. 'baixada' (opcional)
-- é o pivô/inclinação com o EXTRA_B ligado (animação de 'animS' s). Rampa atrás do fim da plataforma:
-- 'rampa' m de comprimento; 'pontaY' = altura (modelo) da ponta da rampa, ou nil para achar o chão.
-- 'parede' = altura da parede/cabeceira na frente da plataforma.
local PERFIS = {
  -- GA Modding Ford Transit carro attrezzi v2.0 (de terceiro), medido no kn5/ksanim
  ga_ford_transit_carro = {
    pivo = { 0.101, 0.8841, -1.6527 }, incl = -0.76,
    baixada = { pivo = { 0.101, 0.8841, -1.6893 }, incl = -6.75 }, animS = 4,
    largura = 0.95, frenteZ = 1.60, trasZ = -3.55, frenteY = 0.055, trasY = -0.06,
    rampa = 2.4, pontaY = nil, parede = 1.2,
  },
  -- Guincho próprio Curva Jota (thread "Criar guincho próprio para a corrida"): plataforma fixa e plana,
  -- 2,55 x 7,5 m, piso a 0,95 m, rampa fixa de 4,20 m (12°) até 6 cm do chão, cabeceira de 1,2 m.
  -- MEDIDAS PROVISÓRIAS de z (frente/fim) e do y do chão: trocar pelas medidas do kn5 montado.
  cj_portitor_ = {
    pivo = { 0, 0, 0 }, incl = 0,
    largura = 1.275, frenteZ = 2.0, trasZ = -5.5, frenteY = 0.95, trasY = 0.95,
    rampa = 4.10, pontaY = 0.06, parede = 1.2, -- rampa = comprimento na horizontal (4,20 m na inclinação)
  },
}
-- carro -> perfil (aceita prefixo, ex.: cj_portitor_450_v01 usa cj_portitor_)
local function perfilDe(id)
  if not id then return nil end
  if PERFIS[id] then return PERFIS[id] end
  for k, v in pairs(PERFIS) do
    if id:sub(1, #k) == k then return v end
  end
  if cfg.carroGuincho ~= '' and id == cfg.carroGuincho then return PERFIS.ga_ford_transit_carro end
  return nil
end

-- dados trocados com a thread de física
local shared = ac.connect({
  ac.StructItem.key('cjGuinchoV3'),
  ativo = ac.StructItem.int32(), seq = ac.StructItem.int32(),
  pos = ac.StructItem.vec3(), side = ac.StructItem.vec3(), up = ac.StructItem.vec3(), look = ac.StructItem.vec3(),
  vel = ac.StructItem.vec3(), chaoY = ac.StructItem.float(),
  largura = ac.StructItem.float(), frenteZ = ac.StructItem.float(), trasZ = ac.StructItem.float(),
  frenteY = ac.StructItem.float(), trasY = ac.StructItem.float(), rampa = ac.StructItem.float(), parede = ac.StructItem.float(),
  raio0 = ac.StructItem.float(), raio1 = ac.StructItem.float(), raio2 = ac.StructItem.float(), raio3 = ac.StructItem.float(),
  noDeck = ac.StructItem.int32(), forcaMax = ac.StructItem.float(),
  wPassos = ac.StructItem.int32(), wErro = ac.StructItem.string(120),
  dLx = ac.StructItem.float(), dLy = ac.StructItem.float(), dLz = ac.StructItem.float(), dH = ac.StructItem.float(),
})

-- ===== thread de física (333 Hz, só o meu carro, índice 0) =====
local WORKER = [[
local P = __input
local S = ac.connect({
  ac.StructItem.key('cjGuinchoV3'),
  ativo = ac.StructItem.int32(), seq = ac.StructItem.int32(),
  pos = ac.StructItem.vec3(), side = ac.StructItem.vec3(), up = ac.StructItem.vec3(), look = ac.StructItem.vec3(),
  vel = ac.StructItem.vec3(), chaoY = ac.StructItem.float(),
  largura = ac.StructItem.float(), frenteZ = ac.StructItem.float(), trasZ = ac.StructItem.float(),
  frenteY = ac.StructItem.float(), trasY = ac.StructItem.float(), rampa = ac.StructItem.float(), parede = ac.StructItem.float(),
  raio0 = ac.StructItem.float(), raio1 = ac.StructItem.float(), raio2 = ac.StructItem.float(), raio3 = ac.StructItem.float(),
  noDeck = ac.StructItem.int32(), forcaMax = ac.StructItem.float(),
  wPassos = ac.StructItem.int32(), wErro = ac.StructItem.string(120),
  dLx = ac.StructItem.float(), dLy = ac.StructItem.float(), dLz = ac.StructItem.float(), dH = ac.StructItem.float(),
})
local ultimoSeq, idade = -1, 0
local sinal = 1 -- sinal da rotação da roda andando para frente (calibrado fora da plataforma)
local FLAG = { 4, 8, 16, 32 }
local function cross(a, b) return vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) end
local function clamp(x) if x > 1 then return 1 elseif x < -1 then return -1 end return x end
local function perfil(z)
  if z > S.frenteZ or z < S.trasZ - S.rampa then return nil end
  if z >= S.trasZ then
    local s = (S.frenteY - S.trasY) / (S.frenteZ - S.trasZ)
    return S.trasY + s * (z - S.trasZ), s, true
  end
  local s = (S.trasY - S.chaoY) / S.rampa
  return S.chaoY + s * (z - (S.trasZ - S.rampa)), s, false
end
local function passo(dt)
  S.wPassos = (S.wPassos + 1) % 1000000000
  if S.ativo ~= 1 then S.noDeck = 0; return end
  if S.seq ~= ultimoSeq then ultimoSeq = S.seq; idade = 0 else idade = idade + dt end
  if idade > 0.5 then return end
  local O = S.pos + S.vel * idade
  local side, up, look = S.side, S.up, S.look
  local frente = physics.getBodyTransform(0, -1).look
  if S.forcaMax == 0 then
    local vf = physics.getPointVelocity(0, physics.getBodyTransform(0, 2).position, false):dot(frente)
    local w = physics.getWheelAngularSpeed(0, 2)
    if math.abs(vf) > 3 and math.abs(w) > 1 then sinal = (w * vf > 0) and 1 or -1 end
  end
  local deck, fmax = 0, 0
  for i = 0, 3 do
    local W = physics.getBodyTransform(0, i)
    local R = i == 0 and S.raio0 or i == 1 and S.raio1 or i == 2 and S.raio2 or S.raio3
    local base = W.position - up * R
    local d = base - O
    local lx, ly, lz = d:dot(side), d:dot(up), d:dot(look)
    if i == 0 then S.dLx = lx; S.dLy = ly; S.dLz = lz; S.dH = perfil(lz) or -99 end
    if math.abs(lx) <= S.largura then
      local h, s, ehDeck = perfil(lz)
      if h then
        local pen = h - ly
        if pen > 0 and pen < P.maxPenetra then
          local k = 1 / math.sqrt(1 + s * s)
          local n = (up - look * s) * k
          local vr = physics.getPointVelocity(0, base, false) - S.vel
          local Fn = P.mola * pen * k - P.amortecedor * vr:dot(n)
          if Fn > 0 then
            if Fn > fmax then fmax = Fn end
            local f = cross(n, W.side)
            if f:length() > 0.1 then
              f:normalize()
              if f:dot(frente) < 0 then f = f * -1 end
              local l = cross(n, f)
              local mu = P.atrito * Fn
              local Fl = clamp((sinal * physics.getWheelAngularSpeed(0, i) * R - vr:dot(f)) / 1.0) * mu
              local Ft = -clamp(vr:dot(l) / 0.5) * mu
              physics.addForce(0, base, false, n * Fn + f * Fl + l * Ft, false)
              physics.addWheelTorque(0, FLAG[i + 1], -sinal * Fl * R)
            else
              physics.addForce(0, base, false, n * Fn, false)
            end
            if ehDeck then deck = deck + FLAG[i + 1] end
          end
        end
      elseif lz > S.frenteZ and lz < S.frenteZ + 0.8 and ly < S.frenteY + S.parede and ly > S.frenteY - 0.3 then
        -- parede da cabine
        local pen = lz - S.frenteZ
        local vn = (physics.getPointVelocity(0, base, false) - S.vel):dot(look)
        local F = P.mola * pen + P.amortecedor * math.max(0, vn)
        if F > 0 then physics.addForce(0, base, false, look * -F, false) end
      end
    end
  end
  S.noDeck = deck
  S.forcaMax = fmax
end
local erroVisto = false
function script.update(dt)
  local ok, err = pcall(passo, dt)
  if not ok and not erroVisto then erroVisto = true; S.wErro = tostring(err):sub(1, 119) end
end
]]

local worker, workerFalhou = nil, false
local function ligarWorker()
  if worker or workerFalhou then return end
  if not physics.allowed() then
    workerFalhou = true
    log('ERRO: physics.allowed() = false')
    if cfg.avisos == 1 then ac.setMessage('Guincho', 'Física de script não liberada: a plataforma não funciona.', nil, 8) end
    return
  end
  worker = true -- a função pode não devolver nada: nunca ligar duas vezes
  physics.startPhysicsWorker(WORKER, {
    mola = cfg.mola, amortecedor = cfg.amortecedor, atrito = cfg.atrito, maxPenetra = cfg.maxPenetra,
  }, function(err)
    log('thread de física terminou:', tostring(err))
  end)
  log('thread de física ligada')
end

-- ===== base da plataforma =====
local guinchos, procuraHa = {}, 99
local vencedor, meuTempo = nil, 0
local diagHa = 0

local function procurarGuinchos()
  local sim = ac.getSim()
  for i = 0, sim.carsCount - 1 do
    local pf = perfilDe(ac.getCarID(i))
    if pf and not guinchos[i] then
      guinchos[i] = { idx = i, fantasma = false, anim = -1, perfil = pf }
      log('guincho achado no carro', i, ac.getDriverName(i))
    end
  end
end

local function eixos(c, pf, anim)
  local T = c.bodyTransform
  local p0, i0 = pf.pivo, pf.incl
  local p1, i1 = p0, i0
  if pf.baixada then p1, i1 = pf.baixada.pivo, pf.baixada.incl end
  local th = math.rad(i0 + (i1 - i0) * anim)
  local px, py, pz = p0[1] + (p1[1] - p0[1]) * anim, p0[2] + (p1[2] - p0[2]) * anim, p0[3] + (p1[3] - p0[3]) * anim
  local cs, sn = math.cos(th), math.sin(th)
  local o = T:transformPoint(vec3(px, py, pz))
  local up = T:transformVector(vec3(0, cs, sn)):normalize()
  local look = T:transformVector(vec3(0, -sn, cs)):normalize()
  local side = T:transformVector(vec3(1, 0, 0)):normalize()
  return o, side, up, look, py
end

local eventoVitoria = ac.OnlineEvent({
  ac.StructItem.key('cjGuinchoVence1'),
  tempo = ac.StructItem.int32(),
}, function(sender, msg)
  if vencedor and cfg.umVencedor == 1 then return end
  local nome = sender and ac.getDriverName(sender.index) or '?'
  vencedor = nome
  log('vencedor:', nome, msg.tempo)
  if cfg.avisos == 1 then ac.setMessage('VENCEDOR!', nome .. ' subiu e parou em cima do guincho!', nil, 10) end
end)

ac.onSessionStart(function() vencedor = nil; meuTempo = 0 end)

local estadoLog = nil
local function estado(txt)
  if estadoLog ~= txt then estadoLog = txt; log(txt) end
end

local function atualizar(dt)
  procuraHa = procuraHa + dt
  if procuraHa > 5 then procuraHa = 0; procurarGuinchos() end

  local euSouGuincho = perfilDe(ac.getCarID(0)) ~= nil
  local eu = ac.getCar(0)

  -- casco do guincho sem colisão com carros (no PC de todos, inclusive de quem dirige)
  for _, g in pairs(guinchos) do
    local c = ac.getCar(g.idx)
    local quer = cfg.fantasma == 1 and c ~= nil and c.isConnected and c.isActive
    local alvo = euSouGuincho and 0 or g.idx
    if quer and not g.fantasma then
      physics.disableCarCollisions(alvo, true, true)
      g.fantasma = true
      log('casco do guincho', g.idx, 'sem colisão com carros (alvo', alvo, ')')
    elseif not quer and g.fantasma then
      physics.disableCarCollisions(alvo, false, true)
      g.fantasma = false
    end
  end
  if euSouGuincho or not eu then
    shared.ativo = 0
    estado('eu dirijo o guincho: sem plataforma virtual neste PC')
    return
  end

  -- guincho mais próximo (até 60 m)
  local melhor, dmin = nil, 60
  for _, g in pairs(guinchos) do
    local c = ac.getCar(g.idx)
    if c and c.isConnected and c.isActive then
      local alvo = c.extraB and 1 or 0
      if g.anim < 0 then g.anim = alvo end
      if not g.perfil.baixada then alvo = 0 end
      local vel = dt / (g.perfil.animS or 4)
      g.anim = g.anim + math.max(-vel, math.min(vel, alvo - g.anim))
      local d = (c.position - eu.position):length()
      if d < dmin then dmin, melhor = d, g end
    end
  end
  if not melhor then shared.ativo = 0; estado('nenhum guincho perto'); return end

  ligarWorker()
  local c = ac.getCar(melhor.idx)
  local pf = melhor.perfil
  local o, side, up, look, pivoY = eixos(c, pf, melhor.anim)
  local chaoY
  if pf.pontaY then
    chaoY = pf.pontaY - pivoY -- rampa fixa: ponta na altura do modelo
  else
    -- altura do chão na ponta da rampa, em coordenadas da plataforma
    local ponta = o + look * (pf.trasZ - pf.rampa) + up * pf.trasY
    local dist = physics.raycastTrack(ponta + vec3(0, 3, 0), vec3(0, -1, 0), 8)
    chaoY = pf.trasY - 0.6
    if dist >= 0 then chaoY = (ponta + vec3(0, 3 - dist - 0.02, 0) - o):dot(up) end
  end
  shared.largura = pf.largura; shared.frenteZ = pf.frenteZ; shared.trasZ = pf.trasZ
  shared.frenteY = pf.frenteY; shared.trasY = pf.trasY; shared.rampa = pf.rampa; shared.parede = pf.parede or 1.2
  shared.pos = o; shared.side = side; shared.up = up; shared.look = look
  shared.vel = c.velocity
  shared.chaoY = chaoY
  shared.raio0 = eu.wheels[0].tyreRadius; shared.raio1 = eu.wheels[1].tyreRadius
  shared.raio2 = eu.wheels[2].tyreRadius; shared.raio3 = eu.wheels[3].tyreRadius
  shared.seq = (shared.seq + 1) % 1000000
  shared.ativo = 1
  estado('plataforma virtual ativa no guincho ' .. melhor.idx)
  if shared.forcaMax > 0 and not melhor.avisouContato then
    melhor.avisouContato = true
    log('primeiro contato com a rampa/plataforma, força', math.floor(shared.forcaMax), 'N')
  end

  -- diagnóstico a cada 1 s quando perto do guincho
  diagHa = diagHa + dt
  if dmin < 15 and diagHa > 1 then
    diagHa = 0
    log(string.format('diag: dist=%.1f m passos=%d roda0 local x=%.2f y=%.2f z=%.2f piso=%.2f deck=%d forca=%.0f guincho=%s plat=%s erro=%s',
      dmin, shared.wPassos, shared.dLx, shared.dLy, shared.dLz, shared.dH, shared.noDeck, shared.forcaMax,
      tostring(c.position), tostring(o), tostring(shared.wErro)))
  end

  -- vitória: 4 rodas na plataforma (bits 4+8+16+32 = 60) e quase parado em relação ao guincho
  if vencedor and cfg.umVencedor == 1 then return end
  local relKmh = (eu.velocity - c.velocity):length() * 3.6
  if shared.noDeck == 60 and relKmh < cfg.velVitoria then
    meuTempo = meuTempo + dt
    if meuTempo >= cfg.tempoVitoria then
      if eventoVitoria({ tempo = math.floor(ac.getSim().currentSessionTime) }, true) then meuTempo = -1e9 end
    end
  elseif meuTempo > 0 then
    -- tolera tremidas curtas (roda saindo do piso por um instante)
    meuTempo = math.max(0, meuTempo - dt * 3)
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
