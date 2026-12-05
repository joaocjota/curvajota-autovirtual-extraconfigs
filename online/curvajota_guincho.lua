-- Curva Jota: corrida de subir no guincho (script online do servidor, CSP). v3.20
--
-- MODO 3 (padrão, SEMPRE PRONTO): a rampa e a plataforma viram um pedaço de pista (physics.addTrackSurface)
-- refeito a cada quadro na posição do guincho, andando ou parado. O casco do guincho nunca colide com os
-- carros. Vence quem ficar com as 4 rodas na plataforma, parado em relação ao guincho, com ele andando.
--
-- MODO 1 (padrão, PARADO): o guincho anda com física normal e colide como qualquer carro. Quando ele fica
-- parado, a rampa e a plataforma viram um pedaço de pista (physics.addTrackSurface) no lugar exato dele, e o
-- casco do guincho deixa de colidir com os carros em TODOS os PCs (inclusive no de quem dirige o guincho, senão
-- o carro que sobe empurra o guincho, ele "anda" e a plataforma some). Quando o guincho volta a andar, a
-- plataforma some e o casco volta a colidir assim que nenhum carro estiver em cima/dentro dele.
--
-- MODO 2 (experimental, ANDANDO):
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
  modo = 3,               -- 3 = SEMPRE PRONTO (padrão): rampa + plataforma viram pista refeita a cada quadro, presa ao
                          --     guincho andando ou parado; o casco do guincho nunca colide com os carros
                          -- 1 = PARADO: o guincho anda com física normal; parado, vira pista (rampa + plataforma)
                          -- 2 = ANDANDO: plataforma virtual na thread de física (experimental; se a thread não
                          --     rodar em 3 s, o script volta sozinho para o modo 1)
  carroGuincho = '',      -- opcional: pasta de outro carro para usar como guincho (usa o perfil do Transit)
  fantasma = 1,           -- 1 = casco do guincho não colide com os carros enquanto a plataforma existe
  -- modo 1 (parado)
  superficie = 'ROAD',    -- KEY do surfaces.ini da pista usada na rampa e na plataforma
  velParado = 2.0,        -- km/h: abaixo disso o guincho conta como parado
  tempoParado = 1.5,      -- s parado antes de criar a plataforma
  moveuDesfazer = 0.40,   -- m: se o guincho andar mais que isso, a plataforma some e o casco volta a colidir
  margemRoda = 0.15,      -- m de folga na altura da roda para contar "em cima da plataforma"
  mostrarContorno = 0,    -- 1 = desenha a plataforma criada (verde)
  -- modo 2 (andando): "pneu" virtual
  mola = 120000,          -- N/m por roda
  amortecedor = 6000,     -- N·s/m por roda
  atrito = 1.0,           -- coeficiente de atrito
  maxPenetra = 0.30,      -- m: abaixo disso a roda não é "pega" pela plataforma
  paredeRecuo = 0.5,      -- v3.20: m antes da frente do piso onde as rodas param (a frente do carro fica antes da cabine)
  pisoAlem = 0.8,         -- v3.20: m de piso virtual depois da frente (embaixo da parede)
  paredeMola = 250000,    -- v3.20: N/m por roda da parede da cabine
  paredeMax = 60000,      -- v3.20: N, força máxima da parede por roda (evita tranco)
  forcaNaRoda = 1,        -- v3.19: 1 = força aplicada na própria roda (suspensão trabalha); 0 = no casco, no ponto da roda
  -- modo 3 (sempre pronto)
  pistaNoMotorista = 0,   -- 1 = o PC de quem dirige o guincho também monta a pista (senão os carros dos outros
                          --     aparecem no chão para ele, porque o carro remoto também usa as rodas na pista local)
  pistaElevar = 0,        -- m, DEBUG: sobe piso, bordas e rampa juntos (testa se o casco do guincho bate na pista)
  faixaRodas = 0,         -- 1 = TESTE: sem piso (nem borda) na largura toda em z = roda do guincho ± faixaRodasMeia
  faixaRodasMeia = 0.6,   -- m
  furosDasRodas = 1,      -- 1 = furos na posição real das rodas do guincho (lida a cada quadro); 0 = do perfil
  furos = 1,              -- 1 = furos no piso em cima das rodas do próprio guincho (perfil com 'furos')
  furoLargura = 0.46,     -- m (lateral)
  furoComprimento = 1.00, -- m (frente/trás; folga para o guincho andar dentro do quadro)
  poseDoMotorista = 1,    -- 1 = plataforma montada pela pose que o PC do motorista manda pela rede (não pela física local)
  poseHz = 20,            -- vezes por segundo que o motorista manda a pose
  raioPista = 20,         -- m: só monta a pista quando um carro está até essa distância do guincho
  refazerCada = 1,        -- refaz a pista a cada N quadros (2 = metade dos avisos Embree, um pouco menos precisa)
  bordaAltura = 0.10,     -- m: borda baixa inclinada nas laterais do piso (0 = sem borda)
  bordaLargura = 0.20,    -- m: largura da borda (sobe de 0 até bordaAltura)
  quadrosApagar = 2,      -- quadros que a pista velha fica antes de ser apagada (evita erro do Embree)         -- m: só monta a pista do guincho que estiver até essa distância do meu carro
  adiantar = 0.0,         -- s extras de adiantamento da pista na direção do movimento do guincho
  -- vitória
  tempoVitoria = 5.0,     -- s com 4 rodas na plataforma, parado em relação ao guincho
  velVitoria = 6.0,       -- km/h de diferença para o guincho (média de ~0,5 s)
  suavizar = 0.5,         -- s da média da diferença de velocidade
  perdaTempo = 1.0,       -- fora da condição, o tempo acumulado cai nesse ritmo (1 = 1 s por s)
  guinchoMinKmh = 10,     -- km/h: no modo 3 o guincho precisa estar andando pelo menos isso (0 = vale parado)
  umVencedor = 1,         -- 1 = um vencedor por sessão
  avisos = 1,
})

local function log(...) ac.log('[CJ_GUINCHO]', ...) end
log('v3.20 carregado, modo =', cfg.modo, 'physics.allowed =', tostring(physics.allowed()))

-- ===== perfis por carro-guincho =====
-- Medidas no espaço do modelo do carro (x lateral, y altura, z para frente). A plataforma tem um pivô
-- (x, y, z) e uma inclinação em X (graus, negativo baixa a traseira); a plataforma é descrita no espaço
-- desse pivô: meia largura, z da frente e do fim, altura do piso na frente e no fim. 'baixada' (opcional)
-- é o pivô/inclinação com o EXTRA_B ligado (animação de 'animS' s). Rampa atrás do fim da plataforma:
-- 'rampa' m de comprimento; 'pontaY' = altura (modelo) da ponta da rampa, ou nil para achar o chão.
-- 'parede' = altura da parede/cabeceira na frente da plataforma.
local PERFIS = {
  -- GA Modding Ford Transit carro attrezzi v2.0 (de terceiro), medido no kn5/ksanim (espaço do modelo)
  -- e levado ao espaço do corpo pelo GRAPHICS_OFFSET -0.03,-0.63,-0.5 do car.ini
  -- (v3.4 e antes usavam o espaço do modelo direto: plataforma 0,63 m alta e 0,5 m para a frente)
  ga_ford_transit_carro = {
    pivo = { 0.071, 0.2541, -2.1527 }, incl = -0.76,
    baixada = { pivo = { 0.071, 0.2541, -2.1893 }, incl = -6.75 }, animS = 4,
    largura = 0.95, frenteZ = 1.60, trasZ = -3.55, frenteY = 0.055, trasY = -0.06,
    rampa = 2.4, pontaY = nil, parede = 1.2,
  },
  -- Guincho próprio Curva Jota (thread "Criar guincho próprio para a corrida"): plataforma fixa e plana,
  -- 2,55 x 7,5 m, piso a 0,95 m, rampa fixa de 4,20 m (12°) até 6 cm do chão, cabeceira de 1,2 m.
  -- MEDIDAS PROVISÓRIAS de z (frente/fim) e do y do chão: trocar pelas medidas do kn5 montado.
  cj_portitor_ = {
    -- pivô = origem do modelo (no chão, meio do entre-eixos). O bodyTransform do CSP já é a origem do modelo
    -- (diag no jogo, 29/11: roda no chão dava y=1,00 com pivô {0,-1,0.28}), então o pivô é {0,0,0}
    pivo = { 0, 0, 0 }, incl = 0,
    -- casco com colisão normal (Jota 29/11 23:21Z: "quero uma física normal no caminhão guincho inteiro").
    -- O collider do Portitor é só cabine + laje embaixo do piso (y 0,50 a 0,85), nada acima do piso nem na rampa,
    -- então o carro em cima da plataforma (rodas em y 0,95) não encosta nele.
    fantasma = false,
    -- ponto de raycast das rodas traseiras do próprio guincho (x ±0,92, z -2,80): furo no piso em cima delas
    furos = { { x = 0.92, z = -2.80 } },
    largura = 1.275, frenteZ = 1.70, trasZ = -5.80, frenteY = 0.95, trasY = 0.95,
    rampa = 4.10, pontaLocal = 0.06, parede = 1.2, -- rampa = comprimento na horizontal (4,20 m na inclinação)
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
  w0 = ac.StructItem.float(), w1 = ac.StructItem.float(), w2 = ac.StructItem.float(), w3 = ac.StructItem.float(),
  wInfo = ac.StructItem.string(120),
}, false, ac.SharedNamespace.Shared)

-- ===== thread de física (333 Hz, só o meu carro, índice 0) =====
local WORKER = [[
-- na thread de física os dados de entrada ficam em worker.input (__input é de versões antigas)
local P = (worker and worker.input) or __input or {}
P.mola = P.mola or 120000; P.amortecedor = P.amortecedor or 6000; P.atrito = P.atrito or 1; P.maxPenetra = P.maxPenetra or 0.3
if P.forcaNaRoda == nil then P.forcaNaRoda = 1 end
P.paredeRecuo = P.paredeRecuo or 0.5; P.pisoAlem = P.pisoAlem or 0.8; P.paredeMola = P.paredeMola or 250000; P.paredeMax = P.paredeMax or 60000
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
  w0 = ac.StructItem.float(), w1 = ac.StructItem.float(), w2 = ac.StructItem.float(), w3 = ac.StructItem.float(),
  wInfo = ac.StructItem.string(120),
}, false, ac.SharedNamespace.Shared)
local ultimoSeq, idade = -1, 0
local sinal = 1 -- sinal da rotação da roda andando para frente (calibrado fora da plataforma)
local FLAG = { 4, 8, 16, 32 }
local function cross(a, b) return vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) end
local function clamp(x) if x > 1 then return 1 elseif x < -1 then return -1 end return x end
-- v3.19: rotação da roda pela função da thread de física se existir; senão a que o script principal manda
local temW = type(physics.getWheelAngularSpeed) == 'function'
local function rotRoda(i)
  if temW then
    local ok, v = pcall(physics.getWheelAngularSpeed, 0, i)
    if ok and type(v) == 'number' then return v end
    temW = false
  end
  return i == 0 and S.w0 or i == 1 and S.w1 or i == 2 and S.w2 or S.w3
end
-- v3.19: força na própria roda (a suspensão trabalha); se a chamada com roda falhar, volta para o casco
local naRoda = P.forcaNaRoda == 1
local function empurrar(pos, F, i)
  if naRoda then
    local ok = pcall(physics.addForce, 0, pos, false, F, false, i)
    if ok then return end
    naRoda = false
  end
  physics.addForce(0, pos, false, F, false)
end
S.wInfo = 'getWheelAngularSpeed=' .. tostring(temW) .. ' getBodyTransform=' .. type(physics.getBodyTransform)
  .. ' getPointVelocity=' .. type(physics.getPointVelocity) .. ' addWheelTorque=' .. type(physics.addWheelTorque)
local function perfil(z)
  -- v3.20: o piso continua P.pisoAlem m depois da frente (embaixo da parede), para a roda nunca cair na cabine
  if z > S.frenteZ + P.pisoAlem or z < S.trasZ - S.rampa then return nil end
  if z > S.frenteZ then return S.frenteY, 0, true end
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
    local w = rotRoda(2)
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
              local Fl = clamp((sinal * rotRoda(i) * R - vr:dot(f)) / 1.0) * mu
              local Ft = -clamp(vr:dot(l) / 0.5) * mu
              empurrar(base, n * Fn + f * Fl + l * Ft, i)
              physics.addWheelTorque(0, FLAG[i + 1], -sinal * Fl * R)
            else
              empurrar(base, n * Fn, i)
            end
            if ehDeck then deck = deck + FLAG[i + 1] end
          end
        end
      end
      -- v3.20: parede da cabine independente do piso, recuada P.paredeRecuo m (o para-choque fica antes da cabine)
      local zp = S.frenteZ - P.paredeRecuo
      if lz > zp and lz < S.frenteZ + P.pisoAlem and ly < S.frenteY + S.parede and ly > S.frenteY - 0.4 then
        local pen = lz - zp
        local vn = (physics.getPointVelocity(0, base, false) - S.vel):dot(look)
        local F = math.min(P.paredeMax, P.paredeMola * pen + P.amortecedor * math.max(0, vn))
        if F > 0 then physics.addForce(0, base, false, look * -F, false) end
      end
    end
  end
  S.noDeck = deck
  S.forcaMax = fmax
end
local erroVisto = false
local avisouVivo = false
function script.update(dt)
  if not avisouVivo then avisouVivo = true; pcall(ac.log, '[CJ_GUINCHO] thread de física rodando') end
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
    forcaNaRoda = cfg.forcaNaRoda, paredeRecuo = cfg.paredeRecuo, pisoAlem = cfg.pisoAlem, paredeMola = cfg.paredeMola, paredeMax = cfg.paredeMax,
  }, function(err)
    log('thread de física terminou:', tostring(err))
  end)
  log('thread de física ligada')
end

-- ===== base da plataforma =====
local guinchos, procuraHa = {}, 99
local vencedor, meuTempo = nil, 0
local diagHa = 0
local infoLogada = false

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

-- pose do guincho mandada pelo PC de QUEM DIRIGE (a física local do guincho remoto nos outros PCs treme e afunda;
-- montando a plataforma pela pose do motorista, ela não segue essa tremida)
local poses = {}
local eventoPose = ac.OnlineEvent({
  ac.StructItem.key('cjGuinchoPose1'),
  pos = ac.StructItem.vec3(), side = ac.StructItem.vec3(), up = ac.StructItem.vec3(), look = ac.StructItem.vec3(),
  vel = ac.StructItem.vec3(),
}, function(sender, msg)
  if not sender or sender.index == 0 then return end
  poses[sender.index] = { pos = msg.pos:clone(), side = msg.side:clone(), up = msg.up:clone(), look = msg.look:clone(),
    vel = msg.vel:clone(), t = os.clock() }
end)
local poseHa, avisouPose = 0, {}
local function mandarPose(dt)
  poseHa = poseHa + dt
  if poseHa < 1 / cfg.poseHz then return end
  poseHa = 0
  local c = ac.getCar(0)
  local T = c.bodyTransform
  eventoPose({ pos = T.position, side = T.side, up = T.up, look = T.look, vel = c.velocity })
end
local function transformDe(c)
  if cfg.poseDoMotorista == 1 and c.index and poses[c.index] then
    local P = poses[c.index]
    local idade = os.clock() - P.t
    if idade < 0.6 then
      if not avisouPose[c.index] then avisouPose[c.index] = true; log('usando pose do motorista para o guincho', c.index) end
      local pos = P.pos + P.vel * idade
      local side, up, look = P.side, P.up, P.look
      return {
        position = pos, side = side, up = up, look = look,
        transformPoint = function(_, v) return pos + side * v.x + up * v.y + look * v.z end,
        transformVector = function(_, v) return side * v.x + up * v.y + look * v.z end,
      }
    end
  end
  return c.bodyTransform
end

local function eixos(c, pf, anim)
  local T = transformDe(c)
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
local function estado(txt, g)
  -- g = guincho: cada guincho guarda o próprio último estado (senão dois guinchos relogam todo quadro)
  if g then
    if g.estadoLog ~= txt then g.estadoLog = txt; log(txt) end
  elseif estadoLog ~= txt then estadoLog = txt; log(txt) end
end

-- ===== MODO 1: parado = pedaço de pista =====
-- velocidade pelo vetor (speedKmh de carro remoto vem errado: 350-410 km/h no log de 29/11)
local function kmh(c) return c.velocity:length() * 3.6 end
local function ponto(o, side, up, look, x, y, z) return o + side * x + up * y + look * z end

local function chaoDaRampa(pf, o, side, up, look, pivoY)
  if pf.pontaLocal then return pf.pontaLocal end
  if pf.pontaY then return pf.pontaY - pivoY end
  -- altura do chão na ponta da rampa, em coordenadas da plataforma
  local ponta = ponto(o, side, up, look, 0, pf.trasY, pf.trasZ - pf.rampa)
  local dist = physics.raycastTrack(ponta + vec3(0, 3, 0), vec3(0, -1, 0), 8)
  if dist >= 0 then return (ponta + vec3(0, 3 - dist - 0.03, 0) - o):dot(up) end
  return pf.trasY - 0.6
end

local function montarMalha(g, c, adiantar)
  local pf = g.perfil
  local o, side, up, look, pivoY = eixos(c, pf, g.anim)
  if adiantar and adiantar ~= 0 then o = o + c.velocity * adiantar end
  if cfg.pistaElevar ~= 0 then o = o + up * cfg.pistaElevar end -- DEBUG: pista inteira mais alta
  local chaoY = chaoDaRampa(pf, o, side, up, look, pivoY)
  local L = pf.largura
  local h, bw = cfg.bordaAltura, math.min(cfg.bordaLargura, L * 0.4)
  local Li = L - bw
  local function P(x, y, z) return ponto(o, side, up, look, x, y, z) end
  local yF, yT, zF, zT = pf.frenteY, pf.trasY, pf.frenteZ, pf.trasZ
  local v = {
    -- frente: borda esq. (alto), piso esq., piso dir., borda dir. (alto)
    P(-L, yF + h, zF), P(-Li, yF, zF), P(Li, yF, zF), P(L, yF + h, zF),   -- 0..3
    -- fim da plataforma
    P(-L, yT + h, zT), P(-Li, yT, zT), P(Li, yT, zT), P(L, yT + h, zT),   -- 4..7
    -- rampa: emenda (largura toda, no nível do piso) e ponta no chão
    P(-L, yT, zT), P(L, yT, zT),                                           -- 8, 9
    P(-L, chaoY, zT - pf.rampa), P(L, chaoY, zT - pf.rampa),               -- 10, 11
  }
  -- quadrilátero a,b (frente) c,d (trás), com os dois lados de cada triângulo
  local idx = {}
  local function quad(a, b, c, d)
    for _, t in ipairs({ a, b, c, c, b, d, a, c, b, c, d, b }) do idx[#idx + 1] = t end
  end
  -- furos: centros {x, z} no espaço da plataforma. Com furosDasRodas = 1, saem da posição REAL das rodas do
  -- guincho neste PC (c.wheels[i].position); senão, do perfil (espelhado em x)
  local H = {}
  if cfg.furos == 1 then
    if cfg.furosDasRodas == 1 and c.wheels then
      local info = {}
      for i = 0, 3 do
        local w = c.wheels[i]
        if w and w.position then
          local d = w.position - o
          local x, z = d:dot(side), d:dot(look)
          if z > zT - 0.5 and z < zF + 0.5 and math.abs(x) < L + 0.5 then H[#H + 1] = { x = x, z = z } end
          info[#info + 1] = string.format('%d:x=%.2f y=%.2f z=%.2f', i, x, d:dot(up), z)
        end
      end
      if not g.logouRodas then
        g.logouRodas = true
        log('rodas do guincho', g.idx, 'no espaço da plataforma:', table.concat(info, ' '))
      end
    elseif pf.furos then
      for _, f in ipairs(pf.furos) do H[#H + 1] = { x = f.x, z = f.z }; H[#H + 1] = { x = -f.x, z = f.z } end
    end
  end
  if #H > 0 then
    -- piso em grade com furos em cima do ponto de raycast das rodas do próprio guincho: no PC de quem sobe o
    -- guincho remoto também é simulado e a roda dele "pisava" no piso, o guincho afundava/pulava e jogava o carro
    local xs, zs = { -Li, Li }, { zT, zF }
    local hw, hl = cfg.furoLargura * 0.5, cfg.furoComprimento * 0.5
    if cfg.faixaRodas == 1 then
      -- faixa inteira: sem piso na largura toda em z = roda ± faixaRodasMeia
      hw, hl = 2 * L + 1, cfg.faixaRodasMeia
      for _, f in ipairs(H) do f.x = 0 end
    end
    for _, f in ipairs(H) do
      xs[#xs + 1] = math.max(-Li, math.min(Li, f.x - hw)); xs[#xs + 1] = math.max(-Li, math.min(Li, f.x + hw))
      zs[#zs + 1] = math.max(zT, math.min(zF, f.z - hl)); zs[#zs + 1] = math.max(zT, math.min(zF, f.z + hl))
    end
    table.sort(xs); table.sort(zs)
    local function dentroFuro(x, z)
      for _, f in ipairs(H) do
        if math.abs(x - f.x) < hw and math.abs(z - f.z) < hl then return true end
      end
      return false
    end
    local function yDe(z) return yT + (yF - yT) * (z - zT) / (zF - zT) end
    for i = 1, #xs - 1 do
      for j = 1, #zs - 1 do
        local x0, x1, z0, z1 = xs[i], xs[i + 1], zs[j], zs[j + 1]
        if x1 - x0 > 1e-4 and z1 - z0 > 1e-4 and not dentroFuro((x0 + x1) * 0.5, (z0 + z1) * 0.5) then
          local n = #v
          v[n + 1] = P(x0, yDe(z1), z1); v[n + 2] = P(x1, yDe(z1), z1)
          v[n + 3] = P(x0, yDe(z0), z0); v[n + 4] = P(x1, yDe(z0), z0)
          quad(n, n + 1, n + 2, n + 3)
        end
      end
    end
  else
    quad(1, 2, 5, 6)              -- piso
  end
  if cfg.faixaRodas == 1 and #H > 0 then
    -- bordas em pedaços, pulando as faixas das rodas
    local cortes = { zT, zF }
    for _, f in ipairs(H) do
      cortes[#cortes + 1] = math.max(zT, math.min(zF, f.z - cfg.faixaRodasMeia))
      cortes[#cortes + 1] = math.max(zT, math.min(zF, f.z + cfg.faixaRodasMeia))
    end
    table.sort(cortes)
    local function yDe(z) return yT + (yF - yT) * (z - zT) / (zF - zT) end
    for j = 1, #cortes - 1 do
      local z0, z1 = cortes[j], cortes[j + 1]
      local zm, livre = (z0 + z1) * 0.5, true
      for _, f in ipairs(H) do if math.abs(zm - f.z) < cfg.faixaRodasMeia then livre = false end end
      if livre and z1 - z0 > 1e-4 then
        for _, lado in ipairs({ -1, 1 }) do
          local n = #v
          v[n + 1] = P(lado * L, yDe(z1) + h, z1); v[n + 2] = P(lado * Li, yDe(z1), z1)
          v[n + 3] = P(lado * L, yDe(z0) + h, z0); v[n + 4] = P(lado * Li, yDe(z0), z0)
          quad(n, n + 1, n + 2, n + 3)
        end
      end
    end
  else
    quad(0, 1, 4, 5)              -- borda esquerda (sobe para fora: empurra a roda de volta para o meio)
    quad(2, 3, 6, 7)              -- borda direita
  end
  quad(8, 9, 10, 11)            -- rampa
  g.base = { o = o, side = side, up = up, look = look }
  return v, idx
end

local function fantasmaGuincho(g, quer)
  if cfg.fantasma ~= 1 or g.perfil.fantasma == false then quer = false end
  if quer == g.fantasma then return end
  local ok, err = pcall(physics.disableCarCollisions, g.idx, quer, true)
  if ok then
    g.fantasma = quer
    log('casco do guincho', g.idx, quer and 'SEM colisão com carros' or 'com colisão de novo')
  else
    log('ERRO disableCarCollisions:', err)
  end
end

local function tirarPlataforma(g, motivo)
  if g.superficie then
    pcall(g.superficie)
    g.superficie = nil
  end
  if g.velhas then
    for _, v in ipairs(g.velhas) do pcall(v.d) end
    g.velhas = nil
  end
  if g.pronto then log('plataforma retirada do guincho', g.idx, motivo or '') end
  g.pronto = false
end

-- algum carro (além do guincho) em cima ou dentro do guincho? Então ainda não pode voltar a colidir.
local function alguemDentro(g, c)
  local T = c.bodyTransform
  local pf = g.perfil
  local sim = ac.getSim()
  for i = 0, sim.carsCount - 1 do
    if i ~= g.idx then
      local o = ac.getCar(i)
      if o and o.isConnected and o.isActive then
        local d = o.position - T.position
        if d:length() < 15 then
          local lx, ly, lz = d:dot(T.side), d:dot(T.up), d:dot(T.look)
          if math.abs(lx) < 2.5 and ly > -1 and ly < 4 and lz < 4 and lz > pf.trasZ - pf.rampa - 3 then return true end
        end
      end
    end
  end
  return false
end

local avisouSemFisica = false
local modoAtual = (cfg.modo == 2 or cfg.modo == 1) and cfg.modo or 3
local function criarPlataforma(g, c, local_)
  tirarPlataforma(g, 'refazendo')
  if not local_ then
    if not physics.allowed() then
      if not avisouSemFisica then
        avisouSemFisica = true
        log('ERRO: physics.allowed() = false')
        if cfg.avisos == 1 then ac.setMessage('Guincho', 'Física de script não liberada: a plataforma não funciona.', nil, 8) end
      end
      return false
    end
    local ok, err = pcall(function()
      local v, idx = montarMalha(g, c)
      local cor = cfg.mostrarContorno == 1 and rgbm(0, 1, 0, 1) or nil
      g.superficie = physics.addTrackSurface(v, idx, cfg.superficie, nil, cor)
    end)
    if not ok then log('ERRO ao criar plataforma:', err); return false end
  else
    -- no PC de quem dirige o guincho não precisa de pista (brigaria com as rodas do próprio guincho)
    montarMalha(g, c)
  end
  g.pos = c.position
  g.pronto = true
  log('plataforma pronta no guincho', g.idx, local_ and '(eu dirijo: só sem colisão)' or '', 'anim', g.anim, 'em', tostring(c.position))
  if cfg.avisos == 1 and not local_ then ac.setMessage('Guincho parado', 'Plataforma liberada: suba e pare em cima!', nil, 4) end
  return true
end

-- vitória (só no PC de quem sobe): 4 rodas na plataforma e parado em relação ao guincho
local relSuave = nil
local function verificarVitoria(dt, eu, g, dmin)
  if not g or not g.pronto or not g.base or not eu then meuTempo = math.max(0, meuTempo - dt * 3); return end
  if vencedor and cfg.umVencedor == 1 then return end
  local c = ac.getCar(g.idx)
  local pf, B = g.perfil, g.base
  local nas, info = 0, ''
  for i = 0, 3 do
    local d = (eu.wheels[i].contactPoint or eu.wheels[i].position) - B.o
    local lx, ly, lz = d:dot(B.side), d:dot(B.up), d:dot(B.look)
    if math.abs(lx) <= pf.largura + 0.05 and lz <= pf.frenteZ + 0.05 and lz >= pf.trasZ then
      local t = (lz - pf.trasZ) / (pf.frenteZ - pf.trasZ)
      local piso = pf.trasY + (pf.frenteY - pf.trasY) * t
      if math.abs(ly - piso) <= cfg.margemRoda then nas = nas + 1 end
    end
    if i == 0 then info = string.format('roda0 x=%.2f y=%.2f z=%.2f', lx, ly, lz) end
  end
  -- diferença de velocidade suavizada (~0,5 s): a posição do guincho remoto chega com ruído da rede
  local relBruto = (eu.velocity - c.velocity):length() * 3.6
  local k = math.min(1, dt / cfg.suavizar)
  relSuave = relSuave and (relSuave + (relBruto - relSuave) * k) or relBruto
  local relKmh = relSuave
  local minG = modoAtual == 3 and cfg.guinchoMinKmh or 0
  local andando = kmh(c) >= minG
  diagHa = diagHa + dt
  if dmin < 15 and diagHa > 1 then
    diagHa = 0
    log(string.format('diag: dist=%.1f m rodas na plataforma=%d %s rel=%.1f km/h guincho=%.1f km/h tempo=%.1f',
      dmin, nas, info, relKmh, kmh(c), math.max(0, meuTempo)))
  end
  if nas == 4 and relKmh < cfg.velVitoria and andando then
    if meuTempo <= 0 and cfg.avisos == 1 then ac.setMessage('Em cima do guincho!', 'Fique parado nele por ' .. cfg.tempoVitoria .. ' s', nil, 2) end
    meuTempo = math.max(meuTempo, 0) + dt
    if meuTempo >= cfg.tempoVitoria then
      if eventoVitoria({ tempo = math.floor(ac.getSim().currentSessionTime) }, true) then meuTempo = -1e9 end
    end
  elseif meuTempo > 0 then
    meuTempo = math.max(0, meuTempo - dt * cfg.perdaTempo)
  end
end

-- ===== MODO 3: sempre pronto (pista refeita a cada quadro) =====
local quadro = 0
local function refazerMovel(g, c, dt)
  if g.velhas then
    while g.velhas[1] and quadro - g.velhas[1].q >= cfg.quadrosApagar do
      pcall(g.velhas[1].d)
      table.remove(g.velhas, 1)
    end
  end
  -- guincho parado (mesma pose e mesma animação): não refaz
  local T = transformDe(c)
  if g.superficie and g.ultPos and (T.position - g.ultPos):length() < 0.005 and (T.look - g.ultLook):length() < 0.0005
    and g.anim == g.ultAnim then return end
  local ok, err = pcall(function()
    local v, idx = montarMalha(g, c, dt * 0.5 + cfg.adiantar)
    local cor = cfg.mostrarContorno == 1 and rgbm(0, 1, 0, 1) or nil
    local nova = physics.addTrackSurface(v, idx, cfg.superficie, nil, cor)
    -- a velha só sai alguns quadros depois: a thread de física ainda pode estar usando a geometria dela
    -- (apagar na hora gerava "Intel Embree error: invalid geometry ID" no log)
    if g.superficie then
      g.velhas = g.velhas or {}
      table.insert(g.velhas, { d = g.superficie, q = quadro })
    end
    g.superficie = nova
    g.ultPos, g.ultLook, g.ultAnim = T.position:clone(), T.look:clone(), g.anim
  end)

  if not ok then
    log('ERRO ao refazer plataforma:', err)
    g.falhouHa = 5
    return
  end
  if not g.pronto then
    g.pronto = true
    log('plataforma sempre pronta no guincho', g.idx)
  end
end

local tempoPista, quadrosPista = 0, 0
local function atualizarMovel(dt, eu)
  local maisPerto, dmin = nil, 1e9
  for _, g in pairs(guinchos) do
    local c = ac.getCar(g.idx)
    local souEu = g.idx == 0
    if not c or not c.isConnected or not c.isActive then
      tirarPlataforma(g, 'guincho saiu')
      fantasmaGuincho(g, false)
    else
      fantasmaGuincho(g, true)
      local d = (not souEu and eu) and (c.position - eu.position):length() or 1e9
      -- distância que decide se a pista é montada: no PC de quem dirige, a do carro mais perto do guincho
      local dPista = d
      if souEu then
        dPista = 1e9
        local sim = ac.getSim()
        for i = 1, sim.carsCount - 1 do
          local o = ac.getCar(i)
          if o and o.isConnected and o.isActive then
            local dd = (o.position - c.position):length()
            if dd < dPista then dPista = dd end
          end
        end
      end
      g.pula = (g.pula or 0) + 1
      if souEu and cfg.pistaNoMotorista ~= 1 then
        estado('eu dirijo o guincho: sem colisão, sem pista neste PC', g)
      elseif dPista > cfg.raioPista then
        tirarPlataforma(g, 'longe')
        estado('guincho ' .. g.idx .. ' longe', g)
      elseif not physics.allowed() then
        estado('ERRO: physics.allowed() = false', g)
      elseif (g.falhouHa or 0) > 0 then
        g.falhouHa = g.falhouHa - dt
      elseif g.superficie and g.pula < cfg.refazerCada then
        -- refaz só a cada N quadros (menos avisos Embree no log)
      else
        g.pula = 0
        local t0 = os.clock()
        refazerMovel(g, c, dt * cfg.refazerCada)
        tempoPista = tempoPista + (os.clock() - t0)
        quadrosPista = quadrosPista + 1
        if quadrosPista >= 300 then
          log(string.format('pista refeita %d vezes, média %.2f ms por vez', quadrosPista, tempoPista / quadrosPista * 1000))
          tempoPista, quadrosPista = 0, 0
        end
        estado('guincho ' .. g.idx .. ': plataforma sempre pronta', g)
      end
      if not souEu and d < dmin then dmin, maisPerto = d, g end
    end
  end
  verificarVitoria(dt, eu, maisPerto, dmin)
end

local function atualizarParado(dt, eu)
  local maisPerto, dmin = nil, 1e9
  for _, g in pairs(guinchos) do
    local c = ac.getCar(g.idx)
    local souEu = g.idx == 0
    if not c or not c.isConnected or not c.isActive then
      tirarPlataforma(g, 'guincho saiu')
      fantasmaGuincho(g, false)
    else
      g.parado = (g.parado or 0)
      if kmh(c) < cfg.velParado then g.parado = g.parado + dt else g.parado = 0 end
      local animParada = g.anim == 0 or g.anim == 1
      if g.pronto then
        local andou = (c.position - g.pos):length() > cfg.moveuDesfazer
        if andou then tirarPlataforma(g, 'guincho andou')
        elseif g.anim ~= g.animFeita then tirarPlataforma(g, 'plataforma mexendo') end
      elseif g.parado >= cfg.tempoParado and animParada and (g.falhouHa or 0) <= 0 then
        if criarPlataforma(g, c, souEu and cfg.pistaNoMotorista ~= 1) then g.animFeita = g.anim else g.falhouHa = 5 end
      end
      if g.falhouHa and g.falhouHa > 0 then g.falhouHa = g.falhouHa - dt end
      -- sem colisão enquanto a plataforma existe; volta quando ninguém estiver em cima/dentro
      if g.pronto then fantasmaGuincho(g, true)
      elseif g.fantasma and not alguemDentro(g, c) then fantasmaGuincho(g, false) end
      estado('guincho ' .. g.idx .. (g.pronto and ': plataforma pronta' or g.parado > 0 and ': parado' or ': andando')
        .. (g.fantasma and ', sem colisão' or ', com colisão'), g)
      if not souEu and eu then
        local d = (c.position - eu.position):length()
        if d < dmin then dmin, maisPerto = d, g end
      end
    end
  end

  verificarVitoria(dt, eu, maisPerto, dmin)
end

local function animar(dt)
  for _, g in pairs(guinchos) do
    local c = ac.getCar(g.idx)
    if c then
      local alvo = (c.extraB and g.perfil.baixada) and 1 or 0
      if g.anim < 0 then g.anim = alvo end
      local vel = dt / (g.perfil.animS or 4)
      g.anim = g.anim + math.max(-vel, math.min(vel, alvo - g.anim))
      if math.abs(g.anim - alvo) < 1e-4 then g.anim = alvo end
    end
  end
end

-- ===== MODO 2: andando (thread de física) =====
local ativoHa = 0

local function atualizarAndando(dt, eu, euSouGuincho)
  for _, g in pairs(guinchos) do
    local c = ac.getCar(g.idx)
    fantasmaGuincho(g, c ~= nil and c.isConnected and c.isActive)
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
      local d = (c.position - eu.position):length()
      if d < dmin then dmin, melhor = d, g end
    end
  end
  if not melhor then shared.ativo = 0; estado('nenhum guincho perto'); return end

  ligarWorker()
  -- a thread de física precisa contar passos; se não contar em 3 s, volta para o modo parado
  ativoHa = ativoHa + dt
  if ativoHa > 3 and shared.wPassos == 0 then
    log('thread de física não rodou (passos=0): mudando para o modo 3')
    shared.ativo = 0
    modoAtual = 3
    return
  end
  local c = ac.getCar(melhor.idx)
  local pf = melhor.perfil
  local o, side, up, look, pivoY = eixos(c, pf, melhor.anim)
  shared.largura = pf.largura; shared.frenteZ = pf.frenteZ; shared.trasZ = pf.trasZ
  shared.frenteY = pf.frenteY; shared.trasY = pf.trasY; shared.rampa = pf.rampa; shared.parede = pf.parede or 1.2
  shared.pos = o; shared.side = side; shared.up = up; shared.look = look
  shared.vel = c.velocity
  shared.chaoY = chaoDaRampa(pf, o, side, up, look, pivoY)
  shared.raio0 = eu.wheels[0].tyreRadius; shared.raio1 = eu.wheels[1].tyreRadius
  shared.raio2 = eu.wheels[2].tyreRadius; shared.raio3 = eu.wheels[3].tyreRadius
  shared.w0 = eu.wheels[0].angularSpeed; shared.w1 = eu.wheels[1].angularSpeed
  shared.w2 = eu.wheels[2].angularSpeed; shared.w3 = eu.wheels[3].angularSpeed
  shared.seq = (shared.seq + 1) % 1000000
  shared.ativo = 1
  estado('plataforma virtual ativa no guincho ' .. melhor.idx)
  if shared.forcaMax > 0 and not melhor.avisouContato then
    melhor.avisouContato = true
    log('primeiro contato com a rampa/plataforma, força', math.floor(shared.forcaMax), 'N')
  end

  diagHa = diagHa + dt
  if dmin < 15 and diagHa > 1 then
    diagHa = 0
    log(string.format('diag: dist=%.1f m passos=%d roda0 local x=%.2f y=%.2f z=%.2f piso=%.2f deck=%d forca=%.0f erro=%s',
      dmin, shared.wPassos, shared.dLx, shared.dLy, shared.dLz, shared.dH, shared.noDeck, shared.forcaMax,
      tostring(shared.wErro)))
    if not infoLogada and shared.wInfo ~= '' then infoLogada = true; log('thread de física: ' .. shared.wInfo) end
  end

  if vencedor and cfg.umVencedor == 1 then return end
  local relKmh = (eu.velocity - c.velocity):length() * 3.6
  if shared.noDeck == 60 and relKmh < cfg.velVitoria then
    meuTempo = meuTempo + dt
    if meuTempo >= cfg.tempoVitoria then
      if eventoVitoria({ tempo = math.floor(ac.getSim().currentSessionTime) }, true) then meuTempo = -1e9 end
    end
  elseif meuTempo > 0 then
    meuTempo = math.max(0, meuTempo - dt * 3)
  end
end

local function atualizar(dt)
  quadro = quadro + 1
  procuraHa = procuraHa + dt
  if procuraHa > 5 then procuraHa = 0; procurarGuinchos() end
  local euSouGuincho = perfilDe(ac.getCarID(0)) ~= nil
  local eu = ac.getCar(0)
  if euSouGuincho and cfg.poseDoMotorista == 1 then mandarPose(dt) end
  animar(dt)
  if modoAtual == 3 then
    atualizarMovel(dt, eu)
  elseif modoAtual == 2 then
    atualizarAndando(dt, eu, euSouGuincho)
  else
    atualizarParado(dt, eu)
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
