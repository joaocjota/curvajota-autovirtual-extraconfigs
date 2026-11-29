-- Curva Jota: peças que caem dos carros viram objetos sólidos na pista (script online do CSP).
--
-- Como funciona: o script de dano do carro (extension/p500_dano.lua dos carros "detritos") solta a peça, faz ela cair
-- e deitar no chão num nó P500_SOLTA_<carro>_<peça> (ou P500_WING_FALL_<carro> para o aerofólio). Este script acha
-- esse nó, espera a peça parar, esconde o nó e põe no mesmo lugar uma cópia da peça (p500_destroco_<peça>.kn5 da
-- pasta do carro) presa a um corpo físico (physics.RigidBody) do tamanho dela. Aí a peça bate, é empurrada e rola.
-- O nó CJ_DETRITOS_SERVIDOR em carsRoot avisa o script do carro que o servidor cuida das peças (ele não deixa
-- outra cópia no reparo).
--
-- Cada PC simula as próprias peças: a posição de uma peça chutada pode ficar diferente de um PC para outro.
-- Ajustes na seção [SCRIPT_...] do servidor (valores abaixo são o padrão).

local cfg = ac.configValues({
  carros = '_detritos',   -- trecho do nome da pasta dos carros que soltam peças
  maxPecas = 120,         -- peças sólidas ao mesmo tempo na pista (as mais velhas somem); 28/11: 120 por causa dos pedaços da v0.9.39
  massa = 1.0,            -- multiplica a massa de todas as peças
  amortecimento = 0.15,   -- amortecimento linear/angular dos corpos
  depurar = 0,            -- 1 = mostra a caixa de colisão de cada peça
  log = 1,
})

local function log(...)
  if cfg.log ~= 1 then return end
  local t = {}
  for i = 1, select('#', ...) do t[#t + 1] = tostring(select(i, ...)) end
  ac.log('[CJ_DETRITOS] ' .. table.concat(t, ' '))
end

-- Peças: pivô (nó *_DMG no modelo), centro e meias medidas da peça (m, eixos do modelo: x esquerda, y cima, z frente)
-- e massa (kg). Medidas da tabela PECAS dos carros detritos v3 (gerar_tabela.py) e pivôs do kn5 da v0.9.36.
local PECAS = {
  asa          = { no = 'WING_FALL', arq = 'p500_asa_destrocos.kn5',     piv = vec3(0, 1.294, -1.4),       c = vec3(0, 1.30, -1.77),         h = vec3(0.57, 0.10, 0.21), kg = 7 },
  splitter     = { arq = 'p500_destroco_splitter.kn5',     piv = vec3(0, 0.085, 1.5),        c = vec3(0, 0.266, 1.715),        h = vec3(0.900, 0.194, 0.230), kg = 6 },
  difusor      = { arq = 'p500_destroco_difusor.kn5',      piv = vec3(0, 0.26, -1.715),      c = vec3(0, 0.277, -1.688),       h = vec3(0.651, 0.192, 0.273), kg = 6 },
  espelho_e    = { arq = 'p500_destroco_espelho_e.kn5',    piv = vec3(0.749, 0.93, 0.665),   c = vec3(0.816, 0.944, 0.606),    h = vec3(0.104, 0.053, 0.078), kg = 1.2 },
  espelho_d    = { arq = 'p500_destroco_espelho_d.kn5',    piv = vec3(-0.749, 0.93, 0.665),  c = vec3(-0.816, 0.944, 0.606),   h = vec3(0.104, 0.053, 0.078), kg = 1.2 },
  carenagem_de = { arq = 'p500_destroco_carenagem_de.kn5', piv = vec3(0.8, 0.72, 1.165),     c = vec3(0.678, 0.449, 1.210),    h = vec3(0.248, 0.287, 0.427), kg = 4 },
  carenagem_dd = { arq = 'p500_destroco_carenagem_dd.kn5', piv = vec3(-0.8, 0.72, 1.165),    c = vec3(-0.678, 0.449, 1.210),   h = vec3(0.248, 0.287, 0.427), kg = 4 },
  carenagem_te = { arq = 'p500_destroco_carenagem_te.kn5', piv = vec3(0.8, 0.72, -1.258),    c = vec3(0.678, 0.517, -1.134),   h = vec3(0.248, 0.348, 0.564), kg = 5 },
  carenagem_td = { arq = 'p500_destroco_carenagem_td.kn5', piv = vec3(-0.8, 0.72, -1.258),   c = vec3(-0.678, 0.517, -1.134),  h = vec3(0.248, 0.348, 0.564), kg = 5 },
  saia_e       = { arq = 'p500_destroco_saia_e.kn5',       piv = vec3(0.8, 0.2, 0),          c = vec3(0.851, 0.155, -0.012),   h = vec3(0.061, 0.080, 0.807), kg = 3 },
  saia_d       = { arq = 'p500_destroco_saia_d.kn5',       piv = vec3(-0.8, 0.2, 0),         c = vec3(-0.851, 0.155, -0.012),  h = vec3(0.061, 0.080, 0.807), kg = 3 },
  parachoque_d = { arq = 'p500_destroco_parachoque_d.kn5', piv = vec3(0, 0.4, 1.8),          c = vec3(0, 0.352, 1.727),        h = vec3(0.804, 0.268, 0.149), kg = 8 },
  parachoque_t = { arq = 'p500_destroco_parachoque_t.kn5', piv = vec3(0, 0.45, -1.8),        c = vec3(0, 0.418, -1.799),       h = vec3(0.809, 0.252, 0.099), kg = 8 },
  -- v0.9.39 detritos 10 (28/11): cada peça em 10 pedaços (retrovisores em 3), um kn5 por pedaço; gerado por gerar_tabela10.py
  parachoque_d_0 = { arq = 'p500_destroco_parachoque_d_0.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(0.308, 0.244, 1.720), h = vec3(0.230, 0.160, 0.146), kg = 0.80 },
  parachoque_d_1 = { arq = 'p500_destroco_parachoque_d_1.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(-0.554, 0.484, 1.730), h = vec3(0.251, 0.136, 0.130), kg = 0.80 },
  parachoque_d_2 = { arq = 'p500_destroco_parachoque_d_2.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(-0.006, 0.257, 1.721), h = vec3(0.236, 0.173, 0.147), kg = 0.80 },
  parachoque_d_3 = { arq = 'p500_destroco_parachoque_d_3.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(-0.640, 0.262, 1.706), h = vec3(0.166, 0.178, 0.131), kg = 0.80 },
  parachoque_d_4 = { arq = 'p500_destroco_parachoque_d_4.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(0.662, 0.391, 1.716), h = vec3(0.142, 0.230, 0.142), kg = 0.80 },
  parachoque_d_5 = { arq = 'p500_destroco_parachoque_d_5.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(0.554, 0.225, 1.714), h = vec3(0.227, 0.141, 0.140), kg = 0.80 },
  parachoque_d_6 = { arq = 'p500_destroco_parachoque_d_6.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(-0.218, 0.353, 1.721), h = vec3(0.193, 0.269, 0.147), kg = 0.80 },
  parachoque_d_7 = { arq = 'p500_destroco_parachoque_d_7.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(-0.428, 0.311, 1.717), h = vec3(0.192, 0.227, 0.143), kg = 0.80 },
  parachoque_d_8 = { arq = 'p500_destroco_parachoque_d_8.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(-0.002, 0.469, 1.725), h = vec3(0.252, 0.154, 0.150), kg = 0.80 },
  parachoque_d_9 = { arq = 'p500_destroco_parachoque_d_9.kn5', piv = vec3(0.0000, 0.4000, 1.8000), c = vec3(0.354, 0.466, 1.800), h = vec3(0.257, 0.156, 0.065), kg = 0.80 },
  parachoque_t_0 = { arq = 'p500_destroco_parachoque_t_0.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(0.684, 0.501, -1.780), h = vec3(0.125, 0.170, 0.080), kg = 0.80 },
  parachoque_t_1 = { arq = 'p500_destroco_parachoque_t_1.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(-0.578, 0.540, -1.794), h = vec3(0.231, 0.131, 0.094), kg = 0.80 },
  parachoque_t_2 = { arq = 'p500_destroco_parachoque_t_2.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(0.125, 0.518, -1.815), h = vec3(0.295, 0.153, 0.083), kg = 0.80 },
  parachoque_t_3 = { arq = 'p500_destroco_parachoque_t_3.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(-0.612, 0.349, -1.794), h = vec3(0.192, 0.187, 0.095), kg = 0.80 },
  parachoque_t_4 = { arq = 'p500_destroco_parachoque_t_4.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(0.246, 0.322, -1.797), h = vec3(0.246, 0.159, 0.098), kg = 0.80 },
  parachoque_t_5 = { arq = 'p500_destroco_parachoque_t_5.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(-0.113, 0.317, -1.795), h = vec3(0.425, 0.155, 0.096), kg = 0.80 },
  parachoque_t_6 = { arq = 'p500_destroco_parachoque_t_6.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(0.444, 0.527, -1.822), h = vec3(0.234, 0.144, 0.073), kg = 0.80 },
  parachoque_t_7 = { arq = 'p500_destroco_parachoque_t_7.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(0.592, 0.282, -1.785), h = vec3(0.215, 0.120, 0.086), kg = 0.80 },
  parachoque_t_8 = { arq = 'p500_destroco_parachoque_t_8.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(0.583, 0.437, -1.832), h = vec3(0.163, 0.148, 0.082), kg = 0.80 },
  parachoque_t_9 = { arq = 'p500_destroco_parachoque_t_9.kn5', piv = vec3(0.0000, 0.4500, -1.8000), c = vec3(-0.247, 0.527, -1.823), h = vec3(0.288, 0.144, 0.075), kg = 0.80 },
  splitter_0 = { arq = 'p500_destroco_splitter_0.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(-0.133, 0.078, 1.833), h = vec3(0.304, 0.010, 0.112), kg = 0.60 },
  splitter_1 = { arq = 'p500_destroco_splitter_1.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(0.604, 0.078, 1.807), h = vec3(0.240, 0.010, 0.133), kg = 0.60 },
  splitter_2 = { arq = 'p500_destroco_splitter_2.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(0.117, 0.078, 1.715), h = vec3(0.345, 0.010, 0.230), kg = 0.60 },
  splitter_3 = { arq = 'p500_destroco_splitter_3.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(0.763, 0.266, 1.691), h = vec3(0.137, 0.194, 0.206), kg = 0.60 },
  splitter_4 = { arq = 'p500_destroco_splitter_4.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(-0.787, 0.266, 1.637), h = vec3(0.113, 0.194, 0.152), kg = 0.60 },
  splitter_5 = { arq = 'p500_destroco_splitter_5.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(0.452, 0.078, 1.628), h = vec3(0.228, 0.010, 0.143), kg = 0.60 },
  splitter_6 = { arq = 'p500_destroco_splitter_6.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(-0.423, 0.078, 1.821), h = vec3(0.305, 0.010, 0.123), kg = 0.60 },
  splitter_7 = { arq = 'p500_destroco_splitter_7.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(0.304, 0.078, 1.798), h = vec3(0.256, 0.010, 0.147), kg = 0.60 },
  splitter_8 = { arq = 'p500_destroco_splitter_8.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(-0.327, 0.078, 1.646), h = vec3(0.354, 0.010, 0.161), kg = 0.60 },
  splitter_9 = { arq = 'p500_destroco_splitter_9.kn5', piv = vec3(0.0000, 0.0850, 1.5000), c = vec3(-0.671, 0.078, 1.701), h = vec3(0.229, 0.010, 0.216), kg = 0.60 },
  difusor_0 = { arq = 'p500_destroco_difusor_0.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(-0.580, 0.270, -1.844), h = vec3(0.071, 0.185, 0.116), kg = 0.60 },
  difusor_1 = { arq = 'p500_destroco_difusor_1.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(0.500, 0.139, -1.573), h = vec3(0.150, 0.039, 0.156), kg = 0.60 },
  difusor_2 = { arq = 'p500_destroco_difusor_2.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(-0.500, 0.160, -1.628), h = vec3(0.150, 0.075, 0.211), kg = 0.60 },
  difusor_3 = { arq = 'p500_destroco_difusor_3.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(0.185, 0.359, -1.828), h = vec3(0.186, 0.111, 0.113), kg = 0.60 },
  difusor_4 = { arq = 'p500_destroco_difusor_4.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(-0.498, 0.223, -1.838), h = vec3(0.153, 0.138, 0.123), kg = 0.60 },
  difusor_5 = { arq = 'p500_destroco_difusor_5.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(0.508, 0.223, -1.784), h = vec3(0.143, 0.138, 0.176), kg = 0.60 },
  difusor_6 = { arq = 'p500_destroco_difusor_6.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(0.303, 0.270, -1.803), h = vec3(0.217, 0.185, 0.157), kg = 0.60 },
  difusor_7 = { arq = 'p500_destroco_difusor_7.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(-0.043, 0.359, -1.790), h = vec3(0.130, 0.111, 0.075), kg = 0.60 },
  difusor_8 = { arq = 'p500_destroco_difusor_8.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(0.580, 0.325, -1.898), h = vec3(0.071, 0.130, 0.062), kg = 0.60 },
  difusor_9 = { arq = 'p500_destroco_difusor_9.kn5', piv = vec3(0.0000, 0.2600, -1.7150), c = vec3(-0.262, 0.359, -1.838), h = vec3(0.109, 0.111, 0.123), kg = 0.60 },
  carenagem_de_0 = { arq = 'p500_destroco_carenagem_de_0.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.605, 0.565, 0.997), h = vec3(0.175, 0.118, 0.174), kg = 0.40 },
  carenagem_de_1 = { arq = 'p500_destroco_carenagem_de_1.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.605, 0.382, 1.480), h = vec3(0.175, 0.186, 0.046), kg = 0.40 },
  carenagem_de_2 = { arq = 'p500_destroco_carenagem_de_2.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.782, 0.331, 0.810), h = vec3(0.147, 0.153, 0.031), kg = 0.40 },
  carenagem_de_3 = { arq = 'p500_destroco_carenagem_de_3.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.796, 0.569, 0.841), h = vec3(0.133, 0.153, 0.061), kg = 0.40 },
  carenagem_de_4 = { arq = 'p500_destroco_carenagem_de_4.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.794, 0.627, 1.029), h = vec3(0.132, 0.113, 0.180), kg = 0.40 },
  carenagem_de_5 = { arq = 'p500_destroco_carenagem_de_5.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.605, 0.601, 1.286), h = vec3(0.175, 0.082, 0.185), kg = 0.40 },
  carenagem_de_6 = { arq = 'p500_destroco_carenagem_de_6.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.605, 0.345, 0.823), h = vec3(0.175, 0.138, 0.019), kg = 0.40 },
  carenagem_de_7 = { arq = 'p500_destroco_carenagem_de_7.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.796, 0.322, 1.567), h = vec3(0.133, 0.160, 0.070), kg = 0.40 },
  carenagem_de_8 = { arq = 'p500_destroco_carenagem_de_8.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.796, 0.569, 1.514), h = vec3(0.133, 0.152, 0.119), kg = 0.40 },
  carenagem_de_9 = { arq = 'p500_destroco_carenagem_de_9.kn5', piv = vec3(0.8000, 0.7200, 1.1650), c = vec3(0.795, 0.647, 1.309), h = vec3(0.132, 0.093, 0.160), kg = 0.40 },
  carenagem_te_0 = { arq = 'p500_destroco_carenagem_te_0.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.795, 0.725, -1.057), h = vec3(0.132, 0.131, 0.151), kg = 0.50 },
  carenagem_te_1 = { arq = 'p500_destroco_carenagem_te_1.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.547, 0.430, -1.563), h = vec3(0.117, 0.211, 0.074), kg = 0.50 },
  carenagem_te_2 = { arq = 'p500_destroco_carenagem_te_2.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.605, 0.440, -0.981), h = vec3(0.175, 0.234, 0.102), kg = 0.50 },
  carenagem_te_3 = { arq = 'p500_destroco_carenagem_te_3.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.796, 0.634, -1.561), h = vec3(0.133, 0.183, 0.136), kg = 0.50 },
  carenagem_te_4 = { arq = 'p500_destroco_carenagem_te_4.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.794, 0.303, -0.740), h = vec3(0.132, 0.135, 0.170), kg = 0.50 },
  carenagem_te_5 = { arq = 'p500_destroco_carenagem_te_5.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.796, 0.749, -1.314), h = vec3(0.133, 0.092, 0.185), kg = 0.50 },
  carenagem_te_6 = { arq = 'p500_destroco_carenagem_te_6.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.605, 0.671, -1.276), h = vec3(0.175, 0.043, 0.230), kg = 0.50 },
  carenagem_te_7 = { arq = 'p500_destroco_carenagem_te_7.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.855, 0.682, -0.794), h = vec3(0.063, 0.183, 0.203), kg = 0.50 },
  carenagem_te_8 = { arq = 'p500_destroco_carenagem_te_8.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.732, 0.373, -1.633), h = vec3(0.197, 0.187, 0.065), kg = 0.50 },
  carenagem_te_9 = { arq = 'p500_destroco_carenagem_te_9.kn5', piv = vec3(0.8000, 0.7200, -1.2580), c = vec3(0.795, 0.519, -0.786), h = vec3(0.132, 0.197, 0.216), kg = 0.50 },
  carenagem_dd_0 = { arq = 'p500_destroco_carenagem_dd_0.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.852, 0.322, 1.567), h = vec3(0.074, 0.160, 0.070), kg = 0.40 },
  carenagem_dd_1 = { arq = 'p500_destroco_carenagem_dd_1.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.781, 0.312, 0.805), h = vec3(0.146, 0.134, 0.024), kg = 0.40 },
  carenagem_dd_2 = { arq = 'p500_destroco_carenagem_dd_2.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.605, 0.400, 1.462), h = vec3(0.175, 0.204, 0.064), kg = 0.40 },
  carenagem_dd_3 = { arq = 'p500_destroco_carenagem_dd_3.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.605, 0.354, 0.826), h = vec3(0.175, 0.146, 0.023), kg = 0.40 },
  carenagem_dd_4 = { arq = 'p500_destroco_carenagem_dd_4.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.605, 0.582, 1.004), h = vec3(0.175, 0.101, 0.167), kg = 0.40 },
  carenagem_dd_5 = { arq = 'p500_destroco_carenagem_dd_5.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.794, 0.572, 0.896), h = vec3(0.132, 0.161, 0.115), kg = 0.40 },
  carenagem_dd_6 = { arq = 'p500_destroco_carenagem_dd_6.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.795, 0.664, 1.325), h = vec3(0.132, 0.076, 0.174), kg = 0.40 },
  carenagem_dd_7 = { arq = 'p500_destroco_carenagem_dd_7.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.605, 0.617, 1.285), h = vec3(0.175, 0.066, 0.165), kg = 0.40 },
  carenagem_dd_8 = { arq = 'p500_destroco_carenagem_dd_8.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.795, 0.678, 1.055), h = vec3(0.132, 0.062, 0.143), kg = 0.40 },
  carenagem_dd_9 = { arq = 'p500_destroco_carenagem_dd_9.kn5', piv = vec3(-0.8000, 0.7200, 1.1650), c = vec3(-0.795, 0.557, 1.512), h = vec3(0.132, 0.158, 0.121), kg = 0.40 },
  carenagem_td_0 = { arq = 'p500_destroco_carenagem_td_0.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.732, 0.368, -1.648), h = vec3(0.197, 0.182, 0.050), kg = 0.50 },
  carenagem_td_1 = { arq = 'p500_destroco_carenagem_td_1.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.679, 0.326, -0.740), h = vec3(0.248, 0.158, 0.170), kg = 0.50 },
  carenagem_td_2 = { arq = 'p500_destroco_carenagem_td_2.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.856, 0.756, -0.745), h = vec3(0.063, 0.109, 0.130), kg = 0.50 },
  carenagem_td_3 = { arq = 'p500_destroco_carenagem_td_3.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.547, 0.662, -1.296), h = vec3(0.117, 0.052, 0.233), kg = 0.50 },
  carenagem_td_4 = { arq = 'p500_destroco_carenagem_td_4.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.605, 0.423, -1.572), h = vec3(0.175, 0.204, 0.065), kg = 0.50 },
  carenagem_td_5 = { arq = 'p500_destroco_carenagem_td_5.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.796, 0.623, -1.591), h = vec3(0.133, 0.185, 0.106), kg = 0.50 },
  carenagem_td_6 = { arq = 'p500_destroco_carenagem_td_6.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.853, 0.549, -0.752), h = vec3(0.074, 0.183, 0.181), kg = 0.50 },
  carenagem_td_7 = { arq = 'p500_destroco_carenagem_td_7.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.605, 0.444, -0.989), h = vec3(0.175, 0.237, 0.110), kg = 0.50 },
  carenagem_td_8 = { arq = 'p500_destroco_carenagem_td_8.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.737, 0.697, -1.002), h = vec3(0.190, 0.167, 0.247), kg = 0.50 },
  carenagem_td_9 = { arq = 'p500_destroco_carenagem_td_9.kn5', piv = vec3(-0.8000, 0.7200, -1.2580), c = vec3(-0.795, 0.719, -1.381), h = vec3(0.132, 0.116, 0.236), kg = 0.50 },
  saia_e_0 = { arq = 'p500_destroco_saia_e_0.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, 0.343), h = vec3(0.062, 0.079, 0.120), kg = 0.30 },
  saia_e_1 = { arq = 'p500_destroco_saia_e_1.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, -0.459), h = vec3(0.062, 0.079, 0.119), kg = 0.30 },
  saia_e_2 = { arq = 'p500_destroco_saia_e_2.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, 0.035), h = vec3(0.062, 0.079, 0.095), kg = 0.30 },
  saia_e_3 = { arq = 'p500_destroco_saia_e_3.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, 0.721), h = vec3(0.062, 0.079, 0.074), kg = 0.30 },
  saia_e_4 = { arq = 'p500_destroco_saia_e_4.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.155, -0.697), h = vec3(0.062, 0.080, 0.121), kg = 0.30 },
  saia_e_5 = { arq = 'p500_destroco_saia_e_5.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, -0.295), h = vec3(0.062, 0.079, 0.095), kg = 0.30 },
  saia_e_6 = { arq = 'p500_destroco_saia_e_6.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, -0.152), h = vec3(0.062, 0.079, 0.096), kg = 0.30 },
  saia_e_7 = { arq = 'p500_destroco_saia_e_7.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, 0.555), h = vec3(0.062, 0.079, 0.097), kg = 0.30 },
  saia_e_8 = { arq = 'p500_destroco_saia_e_8.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, 0.178), h = vec3(0.062, 0.079, 0.096), kg = 0.30 },
  saia_e_9 = { arq = 'p500_destroco_saia_e_9.kn5', piv = vec3(0.8000, 0.2000, 0.0000), c = vec3(0.852, 0.154, -0.600), h = vec3(0.062, 0.079, 0.025), kg = 0.30 },
  saia_d_0 = { arq = 'p500_destroco_saia_d_0.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, 0.508), h = vec3(0.062, 0.079, 0.097), kg = 0.30 },
  saia_d_1 = { arq = 'p500_destroco_saia_d_1.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.851, 0.155, -0.673), h = vec3(0.061, 0.080, 0.145), kg = 0.30 },
  saia_d_2 = { arq = 'p500_destroco_saia_d_2.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, -0.152), h = vec3(0.062, 0.079, 0.190), kg = 0.30 },
  saia_d_3 = { arq = 'p500_destroco_saia_d_3.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, 0.508), h = vec3(0.062, 0.079, 0.097), kg = 0.30 },
  saia_d_4 = { arq = 'p500_destroco_saia_d_4.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, 0.131), h = vec3(0.062, 0.079, 0.096), kg = 0.30 },
  saia_d_5 = { arq = 'p500_destroco_saia_d_5.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, -0.529), h = vec3(0.062, 0.079, 0.190), kg = 0.30 },
  saia_d_6 = { arq = 'p500_destroco_saia_d_6.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, 0.697), h = vec3(0.062, 0.079, 0.098), kg = 0.30 },
  saia_d_7 = { arq = 'p500_destroco_saia_d_7.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, -0.058), h = vec3(0.062, 0.079, 0.096), kg = 0.30 },
  saia_d_8 = { arq = 'p500_destroco_saia_d_8.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, 0.319), h = vec3(0.062, 0.079, 0.097), kg = 0.30 },
  saia_d_9 = { arq = 'p500_destroco_saia_d_9.kn5', piv = vec3(-0.8000, 0.2000, 0.0000), c = vec3(-0.852, 0.154, -0.341), h = vec3(0.062, 0.079, 0.190), kg = 0.30 },
  capo_0 = { arq = 'p500_destroco_capo_0.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(0.203, 0.826, 1.456), h = vec3(0.279, 0.073, 0.257), kg = 1.00 },
  capo_1 = { arq = 'p500_destroco_capo_1.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(0.483, 0.828, 1.425), h = vec3(0.202, 0.065, 0.201), kg = 1.00 },
  capo_2 = { arq = 'p500_destroco_capo_2.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(-0.436, 0.785, 1.544), h = vec3(0.250, 0.094, 0.277), kg = 1.00 },
  capo_3 = { arq = 'p500_destroco_capo_3.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(0.215, 0.871, 1.129), h = vec3(0.273, 0.066, 0.193), kg = 1.00 },
  capo_4 = { arq = 'p500_destroco_capo_4.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(-0.244, 0.856, 1.393), h = vec3(0.244, 0.079, 0.247), kg = 1.00 },
  capo_5 = { arq = 'p500_destroco_capo_5.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(-0.243, 0.879, 1.085), h = vec3(0.243, 0.058, 0.145), kg = 1.00 },
  capo_6 = { arq = 'p500_destroco_capo_6.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(0.492, 0.871, 1.161), h = vec3(0.193, 0.065, 0.224), kg = 1.00 },
  capo_7 = { arq = 'p500_destroco_capo_7.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(-0.044, 0.750, 1.696), h = vec3(0.373, 0.066, 0.142), kg = 1.00 },
  capo_8 = { arq = 'p500_destroco_capo_8.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(-0.474, 0.867, 1.170), h = vec3(0.212, 0.070, 0.234), kg = 1.00 },
  capo_9 = { arq = 'p500_destroco_capo_9.kn5', piv = vec3(0.0000, 0.8987, 0.9350), c = vec3(0.405, 0.764, 1.649), h = vec3(0.277, 0.075, 0.181), kg = 1.00 },
  tampa_0 = { arq = 'p500_destroco_tampa_0.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(-0.327, 0.791, -1.799), h = vec3(0.240, 0.121, 0.039), kg = 1.20 },
  tampa_1 = { arq = 'p500_destroco_tampa_1.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(0.332, 0.848, -1.760), h = vec3(0.234, 0.178, 0.079), kg = 1.20 },
  tampa_2 = { arq = 'p500_destroco_tampa_2.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(0.312, 1.147, -1.558), h = vec3(0.134, 0.107, 0.108), kg = 1.20 },
  tampa_3 = { arq = 'p500_destroco_tampa_3.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(-0.430, 1.145, -1.549), h = vec3(0.135, 0.109, 0.119), kg = 1.20 },
  tampa_4 = { arq = 'p500_destroco_tampa_4.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(0.041, 0.822, -1.779), h = vec3(0.286, 0.153, 0.060), kg = 1.20 },
  tampa_5 = { arq = 'p500_destroco_tampa_5.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(-0.088, 0.989, -1.697), h = vec3(0.229, 0.113, 0.087), kg = 1.20 },
  tampa_6 = { arq = 'p500_destroco_tampa_6.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(-0.315, 0.964, -1.703), h = vec3(0.250, 0.131, 0.089), kg = 1.20 },
  tampa_7 = { arq = 'p500_destroco_tampa_7.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(-0.213, 1.156, -1.550), h = vec3(0.168, 0.097, 0.099), kg = 1.20 },
  tampa_8 = { arq = 'p500_destroco_tampa_8.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(0.423, 1.113, -1.581), h = vec3(0.142, 0.141, 0.151), kg = 1.20 },
  tampa_9 = { arq = 'p500_destroco_tampa_9.kn5', piv = vec3(0.0000, 1.2550, -1.5000), c = vec3(0.050, 1.101, -1.600), h = vec3(0.290, 0.153, 0.149), kg = 1.20 },
  espelho_e_0 = { arq = 'p500_destroco_espelho_e_0.kn5', piv = vec3(0.7490, 0.9300, 0.6650), c = vec3(0.840, 0.957, 0.572), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
  espelho_e_1 = { arq = 'p500_destroco_espelho_e_1.kn5', piv = vec3(0.7490, 0.9300, 0.6650), c = vec3(0.761, 0.920, 0.626), h = vec3(0.049, 0.029, 0.057), kg = 0.40 },
  espelho_e_2 = { arq = 'p500_destroco_espelho_e_2.kn5', piv = vec3(0.7490, 0.9300, 0.6650), c = vec3(0.840, 0.957, 0.534), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
  espelho_d_0 = { arq = 'p500_destroco_espelho_d_0.kn5', piv = vec3(-0.7490, 0.9300, 0.6650), c = vec3(-0.840, 0.957, 0.572), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
  espelho_d_1 = { arq = 'p500_destroco_espelho_d_1.kn5', piv = vec3(-0.7490, 0.9300, 0.6650), c = vec3(-0.761, 0.920, 0.626), h = vec3(0.049, 0.029, 0.057), kg = 0.40 },
  espelho_d_2 = { arq = 'p500_destroco_espelho_d_2.kn5', piv = vec3(-0.7490, 0.9300, 0.6650), c = vec3(-0.840, 0.957, 0.534), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
  asa_0 = { arq = 'p500_destroco_asa_0.kn5', piv = vec3(0.0000, 1.2873, -1.7724), c = vec3(-0.107, 1.274, -1.695), h = vec3(0.178, 0.027, 0.130), kg = 0.70 },
  asa_1 = { arq = 'p500_destroco_asa_1.kn5', piv = vec3(0.0000, 1.2873, -1.7724), c = vec3(0.177, 1.303, -1.815), h = vec3(0.248, 0.057, 0.166), kg = 0.70 },
  asa_2 = { arq = 'p500_destroco_asa_2.kn5', piv = vec3(0.0000, 1.2873, -1.7724), c = vec3(-0.392, 1.274, -1.695), h = vec3(0.178, 0.027, 0.130), kg = 0.70 },
  asa_3 = { arq = 'p500_destroco_asa_3.kn5', piv = vec3(0.0000, 1.2873, -1.7724), c = vec3(-0.392, 1.305, -1.850), h = vec3(0.178, 0.055, 0.130), kg = 0.70 },
  asa_4 = { arq = 'p500_destroco_asa_4.kn5', piv = vec3(0.0000, 1.2873, -1.7724), c = vec3(0.428, 1.282, -1.751), h = vec3(0.143, 0.036, 0.186), kg = 0.70 },
  asa_5 = { arq = 'p500_destroco_asa_5.kn5', piv = vec3(0.0000, 1.2873, -1.7724), c = vec3(0.426, 1.308, -1.859), h = vec3(0.144, 0.051, 0.122), kg = 0.70 },
  asa_6 = { arq = 'p500_destroco_asa_6.kn5', piv = vec3(0.0000, 1.2873, -1.7724), c = vec3(-0.142, 1.308, -1.877), h = vec3(0.143, 0.051, 0.104), kg = 0.70 },
  asa_7 = { arq = 'p500_destroco_asa_7.kn5', piv = vec3(0.0000, 1.2873, -1.7724), c = vec3(0.178, 1.274, -1.695), h = vec3(0.178, 0.027, 0.130), kg = 0.70 },
  asa_8 = { arq = 'p500_destroco_asa_8.kn5', piv = vec3(0.0000, 1.2940, -1.4000), c = vec3(0.575, 1.267, -1.781), h = vec3(0.010, 0.096, 0.295), kg = 0.70 },
  asa_9 = { arq = 'p500_destroco_asa_9.kn5', piv = vec3(0.0000, 1.2940, -1.4000), c = vec3(-0.575, 1.267, -1.781), h = vec3(0.010, 0.096, 0.295), kg = 0.70 },
}

-- 28/11: rivais v0.9.39 detritos 10 (126 pedaços cada, sem tampa traseira): mesmos ids do Adsumus, mas medidas e pivôs
-- da carroceria de cada um. A cópia do kn5 fica em <pista>/extension/cj_detritos/<carro>/ (o .bat dos rivais copia).
local PECAS_CARRO = {
  cj_agata_500_v0939_detritos10 = {
    parachoque_d_0 = { arq = 'p500_destroco_parachoque_d_0.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(-0.023, 0.491, 1.997), h = vec3(0.252, 0.158, 0.087), kg = 0.80 },
    parachoque_d_1 = { arq = 'p500_destroco_parachoque_d_1.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(0.288, 0.244, 1.918), h = vec3(0.183, 0.116, 0.131), kg = 0.80 },
    parachoque_d_2 = { arq = 'p500_destroco_parachoque_d_2.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(-0.564, 0.258, 1.891), h = vec3(0.204, 0.130, 0.138), kg = 0.80 },
    parachoque_d_3 = { arq = 'p500_destroco_parachoque_d_3.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(-0.665, 0.449, 1.868), h = vec3(0.112, 0.230, 0.135), kg = 0.80 },
    parachoque_d_4 = { arq = 'p500_destroco_parachoque_d_4.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(0.591, 0.430, 1.884), h = vec3(0.187, 0.252, 0.150), kg = 0.80 },
    parachoque_d_5 = { arq = 'p500_destroco_parachoque_d_5.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(0.292, 0.469, 1.992), h = vec3(0.207, 0.173, 0.091), kg = 0.80 },
    parachoque_d_6 = { arq = 'p500_destroco_parachoque_d_6.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(0.548, 0.282, 1.893), h = vec3(0.217, 0.155, 0.140), kg = 0.80 },
    parachoque_d_7 = { arq = 'p500_destroco_parachoque_d_7.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(-0.376, 0.458, 1.989), h = vec3(0.221, 0.178, 0.093), kg = 0.80 },
    parachoque_d_8 = { arq = 'p500_destroco_parachoque_d_8.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(-0.299, 0.265, 1.918), h = vec3(0.218, 0.137, 0.131), kg = 0.80 },
    parachoque_d_9 = { arq = 'p500_destroco_parachoque_d_9.kn5', piv = vec3(0.0000, 0.4064, 2.0820), c = vec3(0.014, 0.278, 1.918), h = vec3(0.247, 0.150, 0.131), kg = 0.80 },
    parachoque_t_0 = { arq = 'p500_destroco_parachoque_t_0.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(0.618, 0.564, -2.010), h = vec3(0.192, 0.133, 0.096), kg = 0.80 },
    parachoque_t_1 = { arq = 'p500_destroco_parachoque_t_1.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(0.269, 0.318, -2.011), h = vec3(0.198, 0.156, 0.098), kg = 0.80 },
    parachoque_t_2 = { arq = 'p500_destroco_parachoque_t_2.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(-0.625, 0.317, -2.008), h = vec3(0.181, 0.153, 0.096), kg = 0.80 },
    parachoque_t_3 = { arq = 'p500_destroco_parachoque_t_3.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(-0.466, 0.539, -2.050), h = vec3(0.184, 0.139, 0.058), kg = 0.80 },
    parachoque_t_4 = { arq = 'p500_destroco_parachoque_t_4.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(0.592, 0.367, -2.010), h = vec3(0.218, 0.205, 0.097), kg = 0.80 },
    parachoque_t_5 = { arq = 'p500_destroco_parachoque_t_5.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(-0.302, 0.359, -2.011), h = vec3(0.233, 0.196, 0.097), kg = 0.80 },
    parachoque_t_6 = { arq = 'p500_destroco_parachoque_t_6.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(-0.106, 0.519, -2.029), h = vec3(0.259, 0.158, 0.080), kg = 0.80 },
    parachoque_t_7 = { arq = 'p500_destroco_parachoque_t_7.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(0.013, 0.349, -2.011), h = vec3(0.195, 0.186, 0.097), kg = 0.80 },
    parachoque_t_8 = { arq = 'p500_destroco_parachoque_t_8.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(0.287, 0.535, -2.040), h = vec3(0.247, 0.141, 0.069), kg = 0.80 },
    parachoque_t_9 = { arq = 'p500_destroco_parachoque_t_9.kn5', piv = vec3(0.0000, 0.4307, -2.1055), c = vec3(-0.706, 0.513, -2.000), h = vec3(0.102, 0.177, 0.087), kg = 0.80 },
    splitter_0 = { arq = 'p500_destroco_splitter_0.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(-0.204, 0.078, 1.834), h = vec3(0.246, 0.010, 0.132), kg = 0.60 },
    splitter_1 = { arq = 'p500_destroco_splitter_1.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(0.612, 0.078, 1.881), h = vec3(0.246, 0.010, 0.179), kg = 0.60 },
    splitter_2 = { arq = 'p500_destroco_splitter_2.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(-0.613, 0.078, 1.895), h = vec3(0.247, 0.010, 0.193), kg = 0.60 },
    splitter_3 = { arq = 'p500_destroco_splitter_3.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(0.723, 0.266, 1.830), h = vec3(0.153, 0.194, 0.173), kg = 0.60 },
    splitter_4 = { arq = 'p500_destroco_splitter_4.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(-0.256, 0.078, 2.018), h = vec3(0.243, 0.010, 0.113), kg = 0.60 },
    splitter_5 = { arq = 'p500_destroco_splitter_5.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(-0.448, 0.078, 1.974), h = vec3(0.197, 0.010, 0.144), kg = 0.60 },
    splitter_6 = { arq = 'p500_destroco_splitter_6.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(-0.753, 0.273, 1.801), h = vec3(0.123, 0.188, 0.145), kg = 0.60 },
    splitter_7 = { arq = 'p500_destroco_splitter_7.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(0.047, 0.078, 1.977), h = vec3(0.270, 0.010, 0.155), kg = 0.60 },
    splitter_8 = { arq = 'p500_destroco_splitter_8.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(0.359, 0.078, 1.936), h = vec3(0.295, 0.010, 0.195), kg = 0.60 },
    splitter_9 = { arq = 'p500_destroco_splitter_9.kn5', piv = vec3(0.0000, 0.0850, 1.6720), c = vec3(0.108, 0.078, 1.800), h = vec3(0.324, 0.010, 0.098), kg = 0.60 },
    difusor_0 = { arq = 'p500_destroco_difusor_0.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(-0.585, 0.195, -1.976), h = vec3(0.065, 0.095, 0.155), kg = 0.60 },
    difusor_1 = { arq = 'p500_destroco_difusor_1.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(0.580, 0.249, -2.036), h = vec3(0.070, 0.149, 0.095), kg = 0.60 },
    difusor_2 = { arq = 'p500_destroco_difusor_2.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(-0.352, 0.296, -1.998), h = vec3(0.177, 0.196, 0.134), kg = 0.60 },
    difusor_3 = { arq = 'p500_destroco_difusor_3.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(0.073, 0.377, -2.023), h = vec3(0.160, 0.129, 0.091), kg = 0.60 },
    difusor_4 = { arq = 'p500_destroco_difusor_4.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(0.229, 0.303, -2.031), h = vec3(0.141, 0.203, 0.100), kg = 0.60 },
    difusor_5 = { arq = 'p500_destroco_difusor_5.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(0.580, 0.167, -1.842), h = vec3(0.070, 0.067, 0.210), kg = 0.60 },
    difusor_6 = { arq = 'p500_destroco_difusor_6.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(-0.168, 0.377, -2.023), h = vec3(0.168, 0.129, 0.091), kg = 0.60 },
    difusor_7 = { arq = 'p500_destroco_difusor_7.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(-0.440, 0.140, -1.787), h = vec3(0.090, 0.040, 0.155), kg = 0.60 },
    difusor_8 = { arq = 'p500_destroco_difusor_8.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(-0.580, 0.286, -2.064), h = vec3(0.070, 0.112, 0.067), kg = 0.60 },
    difusor_9 = { arq = 'p500_destroco_difusor_9.kn5', piv = vec3(0.0000, 0.2600, -1.9315), c = vec3(0.360, 0.147, -1.842), h = vec3(0.010, 0.047, 0.210), kg = 0.60 },
    carenagem_de_0 = { arq = 'p500_destroco_carenagem_de_0.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.604, 0.648, 1.197), h = vec3(0.174, 0.035, 0.194), kg = 0.40 },
    carenagem_de_1 = { arq = 'p500_destroco_carenagem_de_1.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.794, 0.349, 1.609), h = vec3(0.131, 0.183, 0.065), kg = 0.40 },
    carenagem_de_2 = { arq = 'p500_destroco_carenagem_de_2.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.794, 0.592, 1.496), h = vec3(0.131, 0.135, 0.171), kg = 0.40 },
    carenagem_de_3 = { arq = 'p500_destroco_carenagem_de_3.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.794, 0.685, 1.191), h = vec3(0.131, 0.043, 0.186), kg = 0.40 },
    carenagem_de_4 = { arq = 'p500_destroco_carenagem_de_4.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.604, 0.359, 1.554), h = vec3(0.174, 0.163, 0.029), kg = 0.40 },
    carenagem_de_5 = { arq = 'p500_destroco_carenagem_de_5.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.794, 0.400, 0.866), h = vec3(0.131, 0.218, 0.079), kg = 0.40 },
    carenagem_de_6 = { arq = 'p500_destroco_carenagem_de_6.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.794, 0.612, 0.953), h = vec3(0.131, 0.108, 0.154), kg = 0.40 },
    carenagem_de_7 = { arq = 'p500_destroco_carenagem_de_7.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.604, 0.555, 0.975), h = vec3(0.174, 0.095, 0.090), kg = 0.40 },
    carenagem_de_8 = { arq = 'p500_destroco_carenagem_de_8.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.604, 0.582, 1.444), h = vec3(0.174, 0.078, 0.093), kg = 0.40 },
    carenagem_de_9 = { arq = 'p500_destroco_carenagem_de_9.kn5', piv = vec3(0.9250, 0.7277, 1.2302), c = vec3(0.604, 0.366, 0.890), h = vec3(0.174, 0.159, 0.030), kg = 0.40 },
    carenagem_te_0 = { arq = 'p500_destroco_carenagem_te_0.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.794, 0.330, -1.726), h = vec3(0.131, 0.141, 0.044), kg = 0.50 },
    carenagem_te_1 = { arq = 'p500_destroco_carenagem_te_1.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.794, 0.338, -0.916), h = vec3(0.131, 0.165, 0.066), kg = 0.50 },
    carenagem_te_2 = { arq = 'p500_destroco_carenagem_te_2.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.794, 0.706, -1.445), h = vec3(0.131, 0.062, 0.127), kg = 0.50 },
    carenagem_te_3 = { arq = 'p500_destroco_carenagem_te_3.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.604, 0.395, -1.670), h = vec3(0.174, 0.177, 0.038), kg = 0.50 },
    carenagem_te_4 = { arq = 'p500_destroco_carenagem_te_4.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.546, 0.627, -1.508), h = vec3(0.116, 0.086, 0.146), kg = 0.50 },
    carenagem_te_5 = { arq = 'p500_destroco_carenagem_te_5.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.604, 0.371, -0.977), h = vec3(0.174, 0.165, 0.027), kg = 0.50 },
    carenagem_te_6 = { arq = 'p500_destroco_carenagem_te_6.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.794, 0.584, -0.969), h = vec3(0.131, 0.165, 0.116), kg = 0.50 },
    carenagem_te_7 = { arq = 'p500_destroco_carenagem_te_7.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.794, 0.688, -1.180), h = vec3(0.131, 0.080, 0.164), kg = 0.50 },
    carenagem_te_8 = { arq = 'p500_destroco_carenagem_te_8.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.736, 0.585, -1.643), h = vec3(0.189, 0.172, 0.125), kg = 0.50 },
    carenagem_te_9 = { arq = 'p500_destroco_carenagem_te_9.kn5', piv = vec3(0.9250, 0.7679, -1.3095), c = vec3(0.604, 0.617, -1.188), h = vec3(0.174, 0.096, 0.194), kg = 0.50 },
    carenagem_dd_0 = { arq = 'p500_destroco_carenagem_dd_0.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.604, 0.346, 1.561), h = vec3(0.174, 0.151, 0.022), kg = 0.40 },
    carenagem_dd_1 = { arq = 'p500_destroco_carenagem_dd_1.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.604, 0.354, 0.883), h = vec3(0.174, 0.147, 0.023), kg = 0.40 },
    carenagem_dd_2 = { arq = 'p500_destroco_carenagem_dd_2.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.794, 0.327, 0.836), h = vec3(0.131, 0.145, 0.050), kg = 0.40 },
    carenagem_dd_3 = { arq = 'p500_destroco_carenagem_dd_3.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.604, 0.578, 1.050), h = vec3(0.174, 0.105, 0.159), kg = 0.40 },
    carenagem_dd_4 = { arq = 'p500_destroco_carenagem_dd_4.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.736, 0.644, 1.085), h = vec3(0.189, 0.084, 0.191), kg = 0.40 },
    carenagem_dd_5 = { arq = 'p500_destroco_carenagem_dd_5.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.604, 0.585, 1.368), h = vec3(0.174, 0.098, 0.178), kg = 0.40 },
    carenagem_dd_6 = { arq = 'p500_destroco_carenagem_dd_6.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.794, 0.557, 1.562), h = vec3(0.131, 0.158, 0.110), kg = 0.40 },
    carenagem_dd_7 = { arq = 'p500_destroco_carenagem_dd_7.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.794, 0.556, 0.880), h = vec3(0.131, 0.145, 0.093), kg = 0.40 },
    carenagem_dd_8 = { arq = 'p500_destroco_carenagem_dd_8.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.794, 0.647, 1.367), h = vec3(0.131, 0.081, 0.135), kg = 0.40 },
    carenagem_dd_9 = { arq = 'p500_destroco_carenagem_dd_9.kn5', piv = vec3(-0.9250, 0.7277, 1.2302), c = vec3(-0.794, 0.310, 1.613), h = vec3(0.131, 0.144, 0.061), kg = 0.40 },
    carenagem_td_0 = { arq = 'p500_destroco_carenagem_td_0.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.604, 0.604, -1.162), h = vec3(0.174, 0.110, 0.181), kg = 0.50 },
    carenagem_td_1 = { arq = 'p500_destroco_carenagem_td_1.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.546, 0.381, -1.680), h = vec3(0.116, 0.162, 0.029), kg = 0.50 },
    carenagem_td_2 = { arq = 'p500_destroco_carenagem_td_2.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.794, 0.315, -0.916), h = vec3(0.131, 0.142, 0.066), kg = 0.50 },
    carenagem_td_3 = { arq = 'p500_destroco_carenagem_td_3.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.794, 0.546, -0.961), h = vec3(0.131, 0.185, 0.110), kg = 0.50 },
    carenagem_td_4 = { arq = 'p500_destroco_carenagem_td_4.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.546, 0.351, -0.967), h = vec3(0.116, 0.145, 0.017), kg = 0.50 },
    carenagem_td_5 = { arq = 'p500_destroco_carenagem_td_5.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.546, 0.619, -1.494), h = vec3(0.116, 0.095, 0.171), kg = 0.50 },
    carenagem_td_6 = { arq = 'p500_destroco_carenagem_td_6.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.794, 0.331, -1.726), h = vec3(0.131, 0.142, 0.044), kg = 0.50 },
    carenagem_td_7 = { arq = 'p500_destroco_carenagem_td_7.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.794, 0.727, -1.432), h = vec3(0.131, 0.041, 0.135), kg = 0.50 },
    carenagem_td_8 = { arq = 'p500_destroco_carenagem_td_8.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.794, 0.595, -1.603), h = vec3(0.131, 0.162, 0.164), kg = 0.50 },
    carenagem_td_9 = { arq = 'p500_destroco_carenagem_td_9.kn5', piv = vec3(-0.9250, 0.7679, -1.3095), c = vec3(-0.736, 0.681, -1.163), h = vec3(0.189, 0.087, 0.210), kg = 0.50 },
    saia_e_0 = { arq = 'p500_destroco_saia_e_0.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, 0.697), h = vec3(0.061, 0.080, 0.101), kg = 0.30 },
    saia_e_1 = { arq = 'p500_destroco_saia_e_1.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, -0.492), h = vec3(0.061, 0.080, 0.100), kg = 0.30 },
    saia_e_2 = { arq = 'p500_destroco_saia_e_2.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, -0.690), h = vec3(0.061, 0.080, 0.099), kg = 0.30 },
    saia_e_3 = { arq = 'p500_destroco_saia_e_3.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, -0.740), h = vec3(0.061, 0.080, 0.149), kg = 0.30 },
    saia_e_4 = { arq = 'p500_destroco_saia_e_4.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, 0.103), h = vec3(0.061, 0.080, 0.100), kg = 0.30 },
    saia_e_5 = { arq = 'p500_destroco_saia_e_5.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, -0.095), h = vec3(0.061, 0.080, 0.100), kg = 0.30 },
    saia_e_6 = { arq = 'p500_destroco_saia_e_6.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, 0.301), h = vec3(0.061, 0.080, 0.101), kg = 0.30 },
    saia_e_7 = { arq = 'p500_destroco_saia_e_7.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, 0.301), h = vec3(0.061, 0.080, 0.101), kg = 0.30 },
    saia_e_8 = { arq = 'p500_destroco_saia_e_8.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, 0.499), h = vec3(0.061, 0.080, 0.101), kg = 0.30 },
    saia_e_9 = { arq = 'p500_destroco_saia_e_9.kn5', piv = vec3(0.9120, 0.2350, -0.0455), c = vec3(0.852, 0.155, -0.294), h = vec3(0.061, 0.080, 0.100), kg = 0.30 },
    saia_d_0 = { arq = 'p500_destroco_saia_d_0.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, -0.492), h = vec3(0.061, 0.080, 0.100), kg = 0.30 },
    saia_d_1 = { arq = 'p500_destroco_saia_d_1.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, 0.697), h = vec3(0.061, 0.080, 0.101), kg = 0.30 },
    saia_d_2 = { arq = 'p500_destroco_saia_d_2.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, 0.103), h = vec3(0.061, 0.080, 0.100), kg = 0.30 },
    saia_d_3 = { arq = 'p500_destroco_saia_d_3.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, -0.294), h = vec3(0.061, 0.080, 0.100), kg = 0.30 },
    saia_d_4 = { arq = 'p500_destroco_saia_d_4.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, 0.499), h = vec3(0.061, 0.080, 0.101), kg = 0.30 },
    saia_d_5 = { arq = 'p500_destroco_saia_d_5.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, 0.004), h = vec3(0.061, 0.080, 0.199), kg = 0.30 },
    saia_d_6 = { arq = 'p500_destroco_saia_d_6.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, 0.598), h = vec3(0.061, 0.080, 0.200), kg = 0.30 },
    saia_d_7 = { arq = 'p500_destroco_saia_d_7.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, -0.740), h = vec3(0.061, 0.080, 0.149), kg = 0.30 },
    saia_d_8 = { arq = 'p500_destroco_saia_d_8.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, -0.294), h = vec3(0.061, 0.080, 0.100), kg = 0.30 },
    saia_d_9 = { arq = 'p500_destroco_saia_d_9.kn5', piv = vec3(-0.9120, 0.2350, -0.0455), c = vec3(-0.852, 0.155, 0.301), h = vec3(0.061, 0.080, 0.101), kg = 0.30 },
    capo_0 = { arq = 'p500_destroco_capo_0.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(0.415, 0.867, 1.404), h = vec3(0.272, 0.029, 0.238), kg = 1.00 },
    capo_1 = { arq = 'p500_destroco_capo_1.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(-0.505, 0.897, 1.098), h = vec3(0.184, 0.026, 0.230), kg = 1.00 },
    capo_2 = { arq = 'p500_destroco_capo_2.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(0.456, 0.766, 1.771), h = vec3(0.226, 0.098, 0.258), kg = 1.00 },
    capo_3 = { arq = 'p500_destroco_capo_3.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(-0.462, 0.849, 1.495), h = vec3(0.226, 0.045, 0.268), kg = 1.00 },
    capo_4 = { arq = 'p500_destroco_capo_4.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(0.198, 0.903, 1.112), h = vec3(0.341, 0.021, 0.243), kg = 1.00 },
    capo_5 = { arq = 'p500_destroco_capo_5.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(0.504, 0.901, 1.041), h = vec3(0.184, 0.022, 0.172), kg = 1.00 },
    capo_6 = { arq = 'p500_destroco_capo_6.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(0.055, 0.749, 1.876), h = vec3(0.339, 0.094, 0.169), kg = 1.00 },
    capo_7 = { arq = 'p500_destroco_capo_7.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(-0.079, 0.842, 1.581), h = vec3(0.315, 0.062, 0.296), kg = 1.00 },
    capo_8 = { arq = 'p500_destroco_capo_8.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(-0.426, 0.745, 1.874), h = vec3(0.256, 0.088, 0.168), kg = 1.00 },
    capo_9 = { arq = 'p500_destroco_capo_9.kn5', piv = vec3(0.0000, 0.9133, 0.8685), c = vec3(-0.198, 0.905, 1.084), h = vec3(0.198, 0.019, 0.215), kg = 1.00 },
    espelho_e_0 = { arq = 'p500_destroco_espelho_e_0.kn5', piv = vec3(0.7824, 0.9302, 0.4400), c = vec3(0.840, 0.957, 0.356), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_e_1 = { arq = 'p500_destroco_espelho_e_1.kn5', piv = vec3(0.7824, 0.9302, 0.4400), c = vec3(0.783, 0.920, 0.408), h = vec3(0.030, 0.029, 0.050), kg = 0.40 },
    espelho_e_2 = { arq = 'p500_destroco_espelho_e_2.kn5', piv = vec3(0.7824, 0.9302, 0.4400), c = vec3(0.840, 0.957, 0.317), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    espelho_d_0 = { arq = 'p500_destroco_espelho_d_0.kn5', piv = vec3(-0.7825, 0.9302, 0.4400), c = vec3(-0.840, 0.957, 0.356), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_d_1 = { arq = 'p500_destroco_espelho_d_1.kn5', piv = vec3(-0.7825, 0.9302, 0.4400), c = vec3(-0.783, 0.920, 0.408), h = vec3(0.030, 0.029, 0.050), kg = 0.40 },
    espelho_d_2 = { arq = 'p500_destroco_espelho_d_2.kn5', piv = vec3(-0.7825, 0.9302, 0.4400), c = vec3(-0.840, 0.957, 0.317), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    asa_0 = { arq = 'p500_destroco_asa_0.kn5', piv = vec3(0.0000, 1.2824, -1.9596), c = vec3(-0.138, 1.297, -2.037), h = vec3(0.138, 0.049, 0.122), kg = 0.70 },
    asa_1 = { arq = 'p500_destroco_asa_1.kn5', piv = vec3(0.0000, 1.2824, -1.9596), c = vec3(0.413, 1.271, -1.885), h = vec3(0.138, 0.025, 0.124), kg = 0.70 },
    asa_2 = { arq = 'p500_destroco_asa_2.kn5', piv = vec3(0.0000, 1.2824, -1.9596), c = vec3(-0.344, 1.271, -1.885), h = vec3(0.206, 0.025, 0.124), kg = 0.70 },
    asa_3 = { arq = 'p500_destroco_asa_3.kn5', piv = vec3(0.0000, 1.2824, -1.9596), c = vec3(-0.413, 1.297, -2.034), h = vec3(0.138, 0.049, 0.125), kg = 0.70 },
    asa_4 = { arq = 'p500_destroco_asa_4.kn5', piv = vec3(0.0000, 1.2824, -1.9596), c = vec3(0.137, 1.276, -1.924), h = vec3(0.206, 0.030, 0.162), kg = 0.70 },
    asa_5 = { arq = 'p500_destroco_asa_5.kn5', piv = vec3(0.0000, 1.2824, -1.9596), c = vec3(0.172, 1.305, -2.081), h = vec3(0.172, 0.041, 0.077), kg = 0.70 },
    asa_6 = { arq = 'p500_destroco_asa_6.kn5', piv = vec3(0.0000, 1.2824, -1.9596), c = vec3(-0.103, 1.269, -1.864), h = vec3(0.103, 0.023, 0.102), kg = 0.70 },
    asa_7 = { arq = 'p500_destroco_asa_7.kn5', piv = vec3(0.0000, 1.2824, -1.9596), c = vec3(0.413, 1.297, -2.037), h = vec3(0.138, 0.049, 0.122), kg = 0.70 },
    asa_8 = { arq = 'p500_destroco_asa_8.kn5', piv = vec3(0.0000, 1.2922, -1.6099), c = vec3(0.555, 1.266, -1.967), h = vec3(0.010, 0.094, 0.285), kg = 0.70 },
    asa_9 = { arq = 'p500_destroco_asa_9.kn5', piv = vec3(0.0000, 1.2922, -1.6099), c = vec3(-0.555, 1.266, -1.967), h = vec3(0.010, 0.094, 0.285), kg = 0.70 },
  },
  cj_lume_500_v0939_detritos10 = {
    parachoque_d_0 = { arq = 'p500_destroco_parachoque_d_0.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(-0.606, 0.480, 1.712), h = vec3(0.193, 0.192, 0.145), kg = 0.80 },
    parachoque_d_1 = { arq = 'p500_destroco_parachoque_d_1.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(0.215, 0.454, 1.818), h = vec3(0.215, 0.169, 0.080), kg = 0.80 },
    parachoque_d_2 = { arq = 'p500_destroco_parachoque_d_2.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(0.576, 0.501, 1.721), h = vec3(0.223, 0.172, 0.153), kg = 0.80 },
    parachoque_d_3 = { arq = 'p500_destroco_parachoque_d_3.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(0.594, 0.295, 1.736), h = vec3(0.205, 0.166, 0.133), kg = 0.80 },
    parachoque_d_4 = { arq = 'p500_destroco_parachoque_d_4.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(-0.251, 0.252, 1.750), h = vec3(0.251, 0.124, 0.146), kg = 0.80 },
    parachoque_d_5 = { arq = 'p500_destroco_parachoque_d_5.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(-0.411, 0.398, 1.805), h = vec3(0.162, 0.229, 0.085), kg = 0.80 },
    parachoque_d_6 = { arq = 'p500_destroco_parachoque_d_6.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(0.369, 0.284, 1.739), h = vec3(0.201, 0.156, 0.136), kg = 0.80 },
    parachoque_d_7 = { arq = 'p500_destroco_parachoque_d_7.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(-0.575, 0.255, 1.727), h = vec3(0.221, 0.127, 0.124), kg = 0.80 },
    parachoque_d_8 = { arq = 'p500_destroco_parachoque_d_8.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(-0.091, 0.455, 1.824), h = vec3(0.185, 0.168, 0.074), kg = 0.80 },
    parachoque_d_9 = { arq = 'p500_destroco_parachoque_d_9.kn5', piv = vec3(0.0000, 0.4019, 1.8945), c = vec3(0.045, 0.278, 1.751), h = vec3(0.258, 0.150, 0.147), kg = 0.80 },
    parachoque_t_0 = { arq = 'p500_destroco_parachoque_t_0.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(-0.700, 0.528, -1.811), h = vec3(0.109, 0.160, 0.085), kg = 0.80 },
    parachoque_t_1 = { arq = 'p500_destroco_parachoque_t_1.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(0.212, 0.533, -1.845), h = vec3(0.279, 0.152, 0.076), kg = 0.80 },
    parachoque_t_2 = { arq = 'p500_destroco_parachoque_t_2.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(0.669, 0.368, -1.818), h = vec3(0.141, 0.203, 0.092), kg = 0.80 },
    parachoque_t_3 = { arq = 'p500_destroco_parachoque_t_3.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(-0.171, 0.539, -1.849), h = vec3(0.171, 0.127, 0.072), kg = 0.80 },
    parachoque_t_4 = { arq = 'p500_destroco_parachoque_t_4.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(0.342, 0.338, -1.823), h = vec3(0.258, 0.174, 0.097), kg = 0.80 },
    parachoque_t_5 = { arq = 'p500_destroco_parachoque_t_5.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(-0.586, 0.376, -1.821), h = vec3(0.221, 0.215, 0.096), kg = 0.80 },
    parachoque_t_6 = { arq = 'p500_destroco_parachoque_t_6.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(0.585, 0.526, -1.823), h = vec3(0.225, 0.170, 0.097), kg = 0.80 },
    parachoque_t_7 = { arq = 'p500_destroco_parachoque_t_7.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(-0.007, 0.317, -1.798), h = vec3(0.202, 0.154, 0.072), kg = 0.80 },
    parachoque_t_8 = { arq = 'p500_destroco_parachoque_t_8.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(-0.263, 0.334, -1.823), h = vec3(0.204, 0.172, 0.098), kg = 0.80 },
    parachoque_t_9 = { arq = 'p500_destroco_parachoque_t_9.kn5', piv = vec3(0.0000, 0.4302, -1.9180), c = vec3(-0.449, 0.529, -1.861), h = vec3(0.201, 0.159, 0.060), kg = 0.80 },
    splitter_0 = { arq = 'p500_destroco_splitter_0.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(-0.169, 0.078, 1.718), h = vec3(0.281, 0.010, 0.204), kg = 0.60 },
    splitter_1 = { arq = 'p500_destroco_splitter_1.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(-0.454, 0.078, 1.829), h = vec3(0.205, 0.010, 0.127), kg = 0.60 },
    splitter_2 = { arq = 'p500_destroco_splitter_2.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(-0.636, 0.078, 1.700), h = vec3(0.264, 0.010, 0.186), kg = 0.60 },
    splitter_3 = { arq = 'p500_destroco_splitter_3.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(0.668, 0.266, 1.679), h = vec3(0.232, 0.194, 0.165), kg = 0.60 },
    splitter_4 = { arq = 'p500_destroco_splitter_4.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(-0.181, 0.078, 1.843), h = vec3(0.296, 0.010, 0.131), kg = 0.60 },
    splitter_5 = { arq = 'p500_destroco_splitter_5.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(0.216, 0.078, 1.878), h = vec3(0.331, 0.010, 0.096), kg = 0.60 },
    splitter_6 = { arq = 'p500_destroco_splitter_6.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(-0.775, 0.273, 1.676), h = vec3(0.101, 0.188, 0.082), kg = 0.60 },
    splitter_7 = { arq = 'p500_destroco_splitter_7.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(0.584, 0.078, 1.755), h = vec3(0.212, 0.010, 0.192), kg = 0.60 },
    splitter_8 = { arq = 'p500_destroco_splitter_8.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(0.288, 0.078, 1.718), h = vec3(0.388, 0.010, 0.204), kg = 0.60 },
    splitter_9 = { arq = 'p500_destroco_splitter_9.kn5', piv = vec3(0.0000, 0.0850, 1.5290), c = vec3(-0.416, 0.078, 1.656), h = vec3(0.255, 0.010, 0.142), kg = 0.60 },
    difusor_0 = { arq = 'p500_destroco_difusor_0.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(-0.585, 0.195, -1.789), h = vec3(0.065, 0.095, 0.155), kg = 0.60 },
    difusor_1 = { arq = 'p500_destroco_difusor_1.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(0.580, 0.249, -1.849), h = vec3(0.070, 0.149, 0.095), kg = 0.60 },
    difusor_2 = { arq = 'p500_destroco_difusor_2.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(-0.352, 0.296, -1.810), h = vec3(0.177, 0.196, 0.134), kg = 0.60 },
    difusor_3 = { arq = 'p500_destroco_difusor_3.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(0.073, 0.377, -1.835), h = vec3(0.160, 0.129, 0.091), kg = 0.60 },
    difusor_4 = { arq = 'p500_destroco_difusor_4.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(0.229, 0.303, -1.844), h = vec3(0.141, 0.203, 0.100), kg = 0.60 },
    difusor_5 = { arq = 'p500_destroco_difusor_5.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(0.580, 0.167, -1.654), h = vec3(0.070, 0.067, 0.210), kg = 0.60 },
    difusor_6 = { arq = 'p500_destroco_difusor_6.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(-0.168, 0.377, -1.835), h = vec3(0.168, 0.129, 0.091), kg = 0.60 },
    difusor_7 = { arq = 'p500_destroco_difusor_7.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(-0.440, 0.140, -1.599), h = vec3(0.090, 0.040, 0.155), kg = 0.60 },
    difusor_8 = { arq = 'p500_destroco_difusor_8.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(-0.580, 0.286, -1.876), h = vec3(0.070, 0.112, 0.068), kg = 0.60 },
    difusor_9 = { arq = 'p500_destroco_difusor_9.kn5', piv = vec3(0.0000, 0.2600, -1.7440), c = vec3(0.360, 0.147, -1.654), h = vec3(0.010, 0.047, 0.210), kg = 0.60 },
    carenagem_de_0 = { arq = 'p500_destroco_carenagem_de_0.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.604, 0.653, 1.156), h = vec3(0.174, 0.029, 0.180), kg = 0.40 },
    carenagem_de_1 = { arq = 'p500_destroco_carenagem_de_1.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.794, 0.688, 1.191), h = vec3(0.131, 0.084, 0.207), kg = 0.40 },
    carenagem_de_2 = { arq = 'p500_destroco_carenagem_de_2.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.604, 0.385, 1.446), h = vec3(0.174, 0.190, 0.049), kg = 0.40 },
    carenagem_de_3 = { arq = 'p500_destroco_carenagem_de_3.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.604, 0.610, 1.326), h = vec3(0.174, 0.060, 0.093), kg = 0.40 },
    carenagem_de_4 = { arq = 'p500_destroco_carenagem_de_4.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.794, 0.318, 1.543), h = vec3(0.131, 0.172, 0.084), kg = 0.40 },
    carenagem_de_5 = { arq = 'p500_destroco_carenagem_de_5.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.794, 0.599, 0.936), h = vec3(0.131, 0.171, 0.162), kg = 0.40 },
    carenagem_de_6 = { arq = 'p500_destroco_carenagem_de_6.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.794, 0.311, 0.782), h = vec3(0.131, 0.147, 0.017), kg = 0.40 },
    carenagem_de_7 = { arq = 'p500_destroco_carenagem_de_7.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.604, 0.347, 0.792), h = vec3(0.174, 0.140, 0.020), kg = 0.40 },
    carenagem_de_8 = { arq = 'p500_destroco_carenagem_de_8.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.546, 0.567, 0.903), h = vec3(0.116, 0.094, 0.100), kg = 0.40 },
    carenagem_de_9 = { arq = 'p500_destroco_carenagem_de_9.kn5', piv = vec3(0.9250, 0.7723, 1.1955), c = vec3(0.794, 0.601, 1.478), h = vec3(0.131, 0.162, 0.145), kg = 0.40 },
    carenagem_te_0 = { arq = 'p500_destroco_carenagem_te_0.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.794, 0.324, -1.705), h = vec3(0.131, 0.152, 0.044), kg = 0.50 },
    carenagem_te_1 = { arq = 'p500_destroco_carenagem_te_1.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.794, 0.694, -1.005), h = vec3(0.131, 0.115, 0.163), kg = 0.50 },
    carenagem_te_2 = { arq = 'p500_destroco_carenagem_te_2.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.736, 0.627, -1.610), h = vec3(0.189, 0.179, 0.137), kg = 0.50 },
    carenagem_te_3 = { arq = 'p500_destroco_carenagem_te_3.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.794, 0.298, -0.875), h = vec3(0.131, 0.145, 0.086), kg = 0.50 },
    carenagem_te_4 = { arq = 'p500_destroco_carenagem_te_4.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.604, 0.391, -1.652), h = vec3(0.174, 0.173, 0.035), kg = 0.50 },
    carenagem_te_5 = { arq = 'p500_destroco_carenagem_te_5.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.604, 0.635, -1.114), h = vec3(0.174, 0.071, 0.115), kg = 0.50 },
    carenagem_te_6 = { arq = 'p500_destroco_carenagem_te_6.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.794, 0.556, -0.907), h = vec3(0.131, 0.171, 0.117), kg = 0.50 },
    carenagem_te_7 = { arq = 'p500_destroco_carenagem_te_7.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.604, 0.630, -1.408), h = vec3(0.174, 0.084, 0.223), kg = 0.50 },
    carenagem_te_8 = { arq = 'p500_destroco_carenagem_te_8.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.604, 0.394, -0.972), h = vec3(0.174, 0.188, 0.042), kg = 0.50 },
    carenagem_te_9 = { arq = 'p500_destroco_carenagem_te_9.kn5', piv = vec3(0.9250, 0.8125, -1.2690), c = vec3(0.794, 0.741, -1.323), h = vec3(0.131, 0.072, 0.199), kg = 0.50 },
    carenagem_dd_0 = { arq = 'p500_destroco_carenagem_dd_0.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.604, 0.653, 1.210), h = vec3(0.174, 0.029, 0.126), kg = 0.40 },
    carenagem_dd_1 = { arq = 'p500_destroco_carenagem_dd_1.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.794, 0.701, 1.112), h = vec3(0.131, 0.071, 0.184), kg = 0.40 },
    carenagem_dd_2 = { arq = 'p500_destroco_carenagem_dd_2.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.794, 0.380, 0.804), h = vec3(0.131, 0.216, 0.039), kg = 0.40 },
    carenagem_dd_3 = { arq = 'p500_destroco_carenagem_dd_3.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.794, 0.575, 1.436), h = vec3(0.131, 0.195, 0.186), kg = 0.40 },
    carenagem_dd_4 = { arq = 'p500_destroco_carenagem_dd_4.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.604, 0.378, 0.811), h = vec3(0.174, 0.171, 0.038), kg = 0.40 },
    carenagem_dd_5 = { arq = 'p500_destroco_carenagem_dd_5.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.604, 0.307, 1.480), h = vec3(0.174, 0.111, 0.015), kg = 0.40 },
    carenagem_dd_6 = { arq = 'p500_destroco_carenagem_dd_6.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.604, 0.606, 0.978), h = vec3(0.174, 0.076, 0.144), kg = 0.40 },
    carenagem_dd_7 = { arq = 'p500_destroco_carenagem_dd_7.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.604, 0.520, 1.399), h = vec3(0.174, 0.121, 0.089), kg = 0.40 },
    carenagem_dd_8 = { arq = 'p500_destroco_carenagem_dd_8.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.794, 0.641, 0.884), h = vec3(0.131, 0.126, 0.110), kg = 0.40 },
    carenagem_dd_9 = { arq = 'p500_destroco_carenagem_dd_9.kn5', piv = vec3(-0.9250, 0.7723, 1.1955), c = vec3(-0.794, 0.322, 1.546), h = vec3(0.131, 0.176, 0.081), kg = 0.40 },
    carenagem_td_0 = { arq = 'p500_destroco_carenagem_td_0.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.794, 0.710, -1.215), h = vec3(0.131, 0.102, 0.179), kg = 0.50 },
    carenagem_td_1 = { arq = 'p500_destroco_carenagem_td_1.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.604, 0.345, -1.675), h = vec3(0.174, 0.126, 0.013), kg = 0.50 },
    carenagem_td_2 = { arq = 'p500_destroco_carenagem_td_2.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.794, 0.354, -1.699), h = vec3(0.131, 0.183, 0.050), kg = 0.50 },
    carenagem_td_3 = { arq = 'p500_destroco_carenagem_td_3.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.794, 0.336, -0.876), h = vec3(0.131, 0.183, 0.087), kg = 0.50 },
    carenagem_td_4 = { arq = 'p500_destroco_carenagem_td_4.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.546, 0.624, -1.099), h = vec3(0.116, 0.078, 0.111), kg = 0.50 },
    carenagem_td_5 = { arq = 'p500_destroco_carenagem_td_5.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.604, 0.559, -1.583), h = vec3(0.174, 0.112, 0.092), kg = 0.50 },
    carenagem_td_6 = { arq = 'p500_destroco_carenagem_td_6.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.604, 0.685, -1.352), h = vec3(0.174, 0.029, 0.162), kg = 0.50 },
    carenagem_td_7 = { arq = 'p500_destroco_carenagem_td_7.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.794, 0.630, -0.947), h = vec3(0.131, 0.172, 0.150), kg = 0.50 },
    carenagem_td_8 = { arq = 'p500_destroco_carenagem_td_8.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.623, 0.386, -0.897), h = vec3(0.193, 0.180, 0.105), kg = 0.50 },
    carenagem_td_9 = { arq = 'p500_destroco_carenagem_td_9.kn5', piv = vec3(-0.9250, 0.8125, -1.2690), c = vec3(-0.794, 0.627, -1.545), h = vec3(0.131, 0.185, 0.200), kg = 0.50 },
    saia_e_0 = { arq = 'p500_destroco_saia_e_0.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, 0.687), h = vec3(0.061, 0.080, 0.099), kg = 0.30 },
    saia_e_1 = { arq = 'p500_destroco_saia_e_1.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, -0.672), h = vec3(0.061, 0.080, 0.097), kg = 0.30 },
    saia_e_2 = { arq = 'p500_destroco_saia_e_2.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, 0.299), h = vec3(0.061, 0.080, 0.099), kg = 0.30 },
    saia_e_3 = { arq = 'p500_destroco_saia_e_3.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, -0.722), h = vec3(0.061, 0.080, 0.147), kg = 0.30 },
    saia_e_4 = { arq = 'p500_destroco_saia_e_4.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, -0.186), h = vec3(0.061, 0.080, 0.195), kg = 0.30 },
    saia_e_5 = { arq = 'p500_destroco_saia_e_5.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, 0.105), h = vec3(0.061, 0.080, 0.098), kg = 0.30 },
    saia_e_6 = { arq = 'p500_destroco_saia_e_6.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, 0.493), h = vec3(0.061, 0.080, 0.099), kg = 0.30 },
    saia_e_7 = { arq = 'p500_destroco_saia_e_7.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, -0.089), h = vec3(0.061, 0.080, 0.098), kg = 0.30 },
    saia_e_8 = { arq = 'p500_destroco_saia_e_8.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, -0.380), h = vec3(0.061, 0.080, 0.195), kg = 0.30 },
    saia_e_9 = { arq = 'p500_destroco_saia_e_9.kn5', piv = vec3(0.9120, 0.2350, -0.0415), c = vec3(0.852, 0.155, 0.493), h = vec3(0.061, 0.080, 0.099), kg = 0.30 },
    saia_d_0 = { arq = 'p500_destroco_saia_d_0.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, -0.477), h = vec3(0.061, 0.080, 0.098), kg = 0.30 },
    saia_d_1 = { arq = 'p500_destroco_saia_d_1.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, 0.711), h = vec3(0.061, 0.080, 0.075), kg = 0.30 },
    saia_d_2 = { arq = 'p500_destroco_saia_d_2.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, 0.202), h = vec3(0.061, 0.080, 0.050), kg = 0.30 },
    saia_d_3 = { arq = 'p500_destroco_saia_d_3.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, 0.541), h = vec3(0.061, 0.080, 0.099), kg = 0.30 },
    saia_d_4 = { arq = 'p500_destroco_saia_d_4.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, -0.162), h = vec3(0.061, 0.080, 0.122), kg = 0.30 },
    saia_d_5 = { arq = 'p500_destroco_saia_d_5.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, -0.794), h = vec3(0.061, 0.080, 0.075), kg = 0.30 },
    saia_d_6 = { arq = 'p500_destroco_saia_d_6.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, 0.347), h = vec3(0.061, 0.080, 0.099), kg = 0.30 },
    saia_d_7 = { arq = 'p500_destroco_saia_d_7.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, 0.056), h = vec3(0.061, 0.080, 0.098), kg = 0.30 },
    saia_d_8 = { arq = 'p500_destroco_saia_d_8.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, -0.332), h = vec3(0.061, 0.080, 0.049), kg = 0.30 },
    saia_d_9 = { arq = 'p500_destroco_saia_d_9.kn5', piv = vec3(-0.9120, 0.2350, -0.0415), c = vec3(-0.852, 0.155, -0.623), h = vec3(0.061, 0.080, 0.097), kg = 0.30 },
    capo_0 = { arq = 'p500_destroco_capo_0.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(0.456, 0.776, 1.596), h = vec3(0.231, 0.070, 0.244), kg = 1.00 },
    capo_1 = { arq = 'p500_destroco_capo_1.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(-0.444, 0.870, 1.116), h = vec3(0.242, 0.024, 0.154), kg = 1.00 },
    capo_2 = { arq = 'p500_destroco_capo_2.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(-0.058, 0.769, 1.642), h = vec3(0.283, 0.078, 0.218), kg = 1.00 },
    capo_3 = { arq = 'p500_destroco_capo_3.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(-0.464, 0.759, 1.672), h = vec3(0.223, 0.064, 0.180), kg = 1.00 },
    capo_4 = { arq = 'p500_destroco_capo_4.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(0.455, 0.860, 1.170), h = vec3(0.232, 0.033, 0.209), kg = 1.00 },
    capo_5 = { arq = 'p500_destroco_capo_5.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(0.188, 0.846, 1.337), h = vec3(0.188, 0.028, 0.157), kg = 1.00 },
    capo_6 = { arq = 'p500_destroco_capo_6.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(0.011, 0.872, 1.164), h = vec3(0.334, 0.023, 0.203), kg = 1.00 },
    capo_7 = { arq = 'p500_destroco_capo_7.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(0.224, 0.762, 1.676), h = vec3(0.224, 0.071, 0.184), kg = 1.00 },
    capo_8 = { arq = 'p500_destroco_capo_8.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(-0.160, 0.837, 1.386), h = vec3(0.217, 0.030, 0.168), kg = 1.00 },
    capo_9 = { arq = 'p500_destroco_capo_9.kn5', piv = vec3(0.0000, 0.8831, 0.9660), c = vec3(-0.496, 0.835, 1.351), h = vec3(0.191, 0.033, 0.183), kg = 1.00 },
    espelho_e_0 = { arq = 'p500_destroco_espelho_e_0.kn5', piv = vec3(0.7757, 0.9302, 0.6292), c = vec3(0.840, 0.957, 0.543), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_e_1 = { arq = 'p500_destroco_espelho_e_1.kn5', piv = vec3(0.7757, 0.9302, 0.6292), c = vec3(0.778, 0.920, 0.595), h = vec3(0.034, 0.029, 0.051), kg = 0.40 },
    espelho_e_2 = { arq = 'p500_destroco_espelho_e_2.kn5', piv = vec3(0.7757, 0.9302, 0.6292), c = vec3(0.840, 0.957, 0.505), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    espelho_d_0 = { arq = 'p500_destroco_espelho_d_0.kn5', piv = vec3(-0.7757, 0.9302, 0.6292), c = vec3(-0.840, 0.957, 0.543), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_d_1 = { arq = 'p500_destroco_espelho_d_1.kn5', piv = vec3(-0.7757, 0.9302, 0.6292), c = vec3(-0.778, 0.920, 0.595), h = vec3(0.034, 0.029, 0.051), kg = 0.40 },
    espelho_d_2 = { arq = 'p500_destroco_espelho_d_2.kn5', piv = vec3(-0.7757, 0.9302, 0.6292), c = vec3(-0.840, 0.957, 0.505), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    asa_0 = { arq = 'p500_destroco_asa_0.kn5', piv = vec3(0.0000, 1.2248, -1.7925), c = vec3(-0.166, 1.239, -1.870), h = vec3(0.166, 0.047, 0.122), kg = 0.70 },
    asa_1 = { arq = 'p500_destroco_asa_1.kn5', piv = vec3(0.0000, 1.2248, -1.7925), c = vec3(0.397, 1.216, -1.750), h = vec3(0.132, 0.026, 0.156), kg = 0.70 },
    asa_2 = { arq = 'p500_destroco_asa_2.kn5', piv = vec3(0.0000, 1.2248, -1.7925), c = vec3(-0.331, 1.214, -1.718), h = vec3(0.199, 0.024, 0.124), kg = 0.70 },
    asa_3 = { arq = 'p500_destroco_asa_3.kn5', piv = vec3(0.0000, 1.2248, -1.7925), c = vec3(0.133, 1.213, -1.718), h = vec3(0.199, 0.023, 0.124), kg = 0.70 },
    asa_4 = { arq = 'p500_destroco_asa_4.kn5', piv = vec3(0.0000, 1.2248, -1.7925), c = vec3(-0.397, 1.242, -1.867), h = vec3(0.132, 0.044, 0.125), kg = 0.70 },
    asa_5 = { arq = 'p500_destroco_asa_5.kn5', piv = vec3(0.0000, 1.2248, -1.7925), c = vec3(-0.066, 1.216, -1.737), h = vec3(0.133, 0.026, 0.143), kg = 0.70 },
    asa_6 = { arq = 'p500_destroco_asa_6.kn5', piv = vec3(0.0000, 1.2248, -1.7925), c = vec3(0.397, 1.247, -1.901), h = vec3(0.132, 0.040, 0.091), kg = 0.70 },
    asa_7 = { arq = 'p500_destroco_asa_7.kn5', piv = vec3(0.0000, 1.2248, -1.7925), c = vec3(0.099, 1.239, -1.873), h = vec3(0.232, 0.047, 0.119), kg = 0.70 },
    asa_8 = { arq = 'p500_destroco_asa_8.kn5', piv = vec3(0.0000, 1.2386, -1.4223), c = vec3(0.535, 1.212, -1.799), h = vec3(0.010, 0.094, 0.285), kg = 0.70 },
    asa_9 = { arq = 'p500_destroco_asa_9.kn5', piv = vec3(0.0000, 1.2386, -1.4223), c = vec3(-0.535, 1.212, -1.799), h = vec3(0.010, 0.094, 0.285), kg = 0.70 },
  },
  cj_prima_500_v0939_detritos10 = {
    parachoque_d_0 = { arq = 'p500_destroco_parachoque_d_0.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(-0.205, 0.484, 1.822), h = vec3(0.300, 0.149, 0.066), kg = 0.80 },
    parachoque_d_1 = { arq = 'p500_destroco_parachoque_d_1.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(0.582, 0.517, 1.737), h = vec3(0.226, 0.164, 0.143), kg = 0.80 },
    parachoque_d_2 = { arq = 'p500_destroco_parachoque_d_2.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(0.096, 0.267, 1.741), h = vec3(0.141, 0.139, 0.147), kg = 0.80 },
    parachoque_d_3 = { arq = 'p500_destroco_parachoque_d_3.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(0.599, 0.309, 1.735), h = vec3(0.209, 0.181, 0.141), kg = 0.80 },
    parachoque_d_4 = { arq = 'p500_destroco_parachoque_d_4.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(-0.122, 0.246, 1.741), h = vec3(0.239, 0.118, 0.147), kg = 0.80 },
    parachoque_d_5 = { arq = 'p500_destroco_parachoque_d_5.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(0.311, 0.294, 1.741), h = vec3(0.229, 0.166, 0.147), kg = 0.80 },
    parachoque_d_6 = { arq = 'p500_destroco_parachoque_d_6.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(-0.399, 0.296, 1.740), h = vec3(0.192, 0.168, 0.146), kg = 0.80 },
    parachoque_d_7 = { arq = 'p500_destroco_parachoque_d_7.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(-0.655, 0.273, 1.724), h = vec3(0.150, 0.144, 0.130), kg = 0.80 },
    parachoque_d_8 = { arq = 'p500_destroco_parachoque_d_8.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(0.191, 0.497, 1.822), h = vec3(0.191, 0.135, 0.066), kg = 0.80 },
    parachoque_d_9 = { arq = 'p500_destroco_parachoque_d_9.kn5', piv = vec3(0.0000, 0.4061, 1.8849), c = vec3(-0.612, 0.507, 1.733), h = vec3(0.194, 0.174, 0.139), kg = 0.80 },
    parachoque_t_0 = { arq = 'p500_destroco_parachoque_t_0.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(0.582, 0.553, -1.814), h = vec3(0.230, 0.141, 0.096), kg = 0.80 },
    parachoque_t_1 = { arq = 'p500_destroco_parachoque_t_1.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(-0.559, 0.524, -1.814), h = vec3(0.252, 0.169, 0.097), kg = 0.80 },
    parachoque_t_2 = { arq = 'p500_destroco_parachoque_t_2.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(0.545, 0.287, -1.812), h = vec3(0.175, 0.125, 0.095), kg = 0.80 },
    parachoque_t_3 = { arq = 'p500_destroco_parachoque_t_3.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(-0.096, 0.283, -1.793), h = vec3(0.214, 0.122, 0.076), kg = 0.80 },
    parachoque_t_4 = { arq = 'p500_destroco_parachoque_t_4.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(0.647, 0.411, -1.812), h = vec3(0.165, 0.240, 0.096), kg = 0.80 },
    parachoque_t_5 = { arq = 'p500_destroco_parachoque_t_5.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(0.219, 0.512, -1.830), h = vec3(0.276, 0.173, 0.082), kg = 0.80 },
    parachoque_t_6 = { arq = 'p500_destroco_parachoque_t_6.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(-0.219, 0.517, -1.832), h = vec3(0.219, 0.169, 0.080), kg = 0.80 },
    parachoque_t_7 = { arq = 'p500_destroco_parachoque_t_7.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(-0.661, 0.408, -1.808), h = vec3(0.151, 0.242, 0.092), kg = 0.80 },
    parachoque_t_8 = { arq = 'p500_destroco_parachoque_t_8.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(0.233, 0.296, -1.813), h = vec3(0.233, 0.134, 0.096), kg = 0.80 },
    parachoque_t_9 = { arq = 'p500_destroco_parachoque_t_9.kn5', piv = vec3(0.0000, 0.4289, -1.9090), c = vec3(-0.440, 0.307, -1.813), h = vec3(0.236, 0.146, 0.097), kg = 0.80 },
    splitter_0 = { arq = 'p500_destroco_splitter_0.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(-0.124, 0.078, 1.866), h = vec3(0.258, 0.010, 0.099), kg = 0.60 },
    splitter_1 = { arq = 'p500_destroco_splitter_1.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(-0.774, 0.266, 1.727), h = vec3(0.126, 0.194, 0.222), kg = 0.60 },
    splitter_2 = { arq = 'p500_destroco_splitter_2.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(0.787, 0.266, 1.704), h = vec3(0.113, 0.194, 0.199), kg = 0.60 },
    splitter_3 = { arq = 'p500_destroco_splitter_3.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(-0.512, 0.078, 1.800), h = vec3(0.383, 0.010, 0.165), kg = 0.60 },
    splitter_4 = { arq = 'p500_destroco_splitter_4.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(0.223, 0.078, 1.768), h = vec3(0.332, 0.010, 0.197), kg = 0.60 },
    splitter_5 = { arq = 'p500_destroco_splitter_5.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(0.614, 0.078, 1.849), h = vec3(0.285, 0.010, 0.116), kg = 0.60 },
    splitter_6 = { arq = 'p500_destroco_splitter_6.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(-0.675, 0.078, 1.636), h = vec3(0.225, 0.010, 0.131), kg = 0.60 },
    splitter_7 = { arq = 'p500_destroco_splitter_7.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(0.451, 0.078, 1.677), h = vec3(0.227, 0.010, 0.172), kg = 0.60 },
    splitter_8 = { arq = 'p500_destroco_splitter_8.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(-0.229, 0.078, 1.686), h = vec3(0.229, 0.010, 0.181), kg = 0.60 },
    splitter_9 = { arq = 'p500_destroco_splitter_9.kn5', piv = vec3(0.0000, 0.0850, 1.5200), c = vec3(0.225, 0.078, 1.636), h = vec3(0.225, 0.010, 0.131), kg = 0.60 },
    difusor_0 = { arq = 'p500_destroco_difusor_0.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(-0.585, 0.195, -1.780), h = vec3(0.065, 0.095, 0.155), kg = 0.60 },
    difusor_1 = { arq = 'p500_destroco_difusor_1.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(0.580, 0.249, -1.840), h = vec3(0.070, 0.149, 0.095), kg = 0.60 },
    difusor_2 = { arq = 'p500_destroco_difusor_2.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(-0.352, 0.296, -1.801), h = vec3(0.177, 0.196, 0.134), kg = 0.60 },
    difusor_3 = { arq = 'p500_destroco_difusor_3.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(0.073, 0.377, -1.826), h = vec3(0.160, 0.129, 0.091), kg = 0.60 },
    difusor_4 = { arq = 'p500_destroco_difusor_4.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(0.229, 0.303, -1.835), h = vec3(0.141, 0.203, 0.100), kg = 0.60 },
    difusor_5 = { arq = 'p500_destroco_difusor_5.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(0.580, 0.167, -1.645), h = vec3(0.070, 0.067, 0.210), kg = 0.60 },
    difusor_6 = { arq = 'p500_destroco_difusor_6.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(-0.168, 0.377, -1.826), h = vec3(0.168, 0.129, 0.091), kg = 0.60 },
    difusor_7 = { arq = 'p500_destroco_difusor_7.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(-0.440, 0.140, -1.590), h = vec3(0.090, 0.040, 0.155), kg = 0.60 },
    difusor_8 = { arq = 'p500_destroco_difusor_8.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(-0.580, 0.286, -1.867), h = vec3(0.070, 0.112, 0.067), kg = 0.60 },
    difusor_9 = { arq = 'p500_destroco_difusor_9.kn5', piv = vec3(0.0000, 0.2600, -1.7350), c = vec3(0.360, 0.147, -1.645), h = vec3(0.010, 0.047, 0.210), kg = 0.60 },
    carenagem_de_0 = { arq = 'p500_destroco_carenagem_de_0.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.604, 0.399, 0.830), h = vec3(0.174, 0.192, 0.057), kg = 0.40 },
    carenagem_de_1 = { arq = 'p500_destroco_carenagem_de_1.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.794, 0.644, 1.320), h = vec3(0.131, 0.079, 0.200), kg = 0.40 },
    carenagem_de_2 = { arq = 'p500_destroco_carenagem_de_2.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.794, 0.353, 1.528), h = vec3(0.131, 0.185, 0.099), kg = 0.40 },
    carenagem_de_3 = { arq = 'p500_destroco_carenagem_de_3.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.852, 0.572, 0.825), h = vec3(0.073, 0.125, 0.062), kg = 0.40 },
    carenagem_de_4 = { arq = 'p500_destroco_carenagem_de_4.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.736, 0.331, 0.783), h = vec3(0.189, 0.147, 0.020), kg = 0.40 },
    carenagem_de_5 = { arq = 'p500_destroco_carenagem_de_5.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.794, 0.634, 0.984), h = vec3(0.131, 0.089, 0.205), kg = 0.40 },
    carenagem_de_6 = { arq = 'p500_destroco_carenagem_de_6.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.546, 0.596, 1.308), h = vec3(0.116, 0.085, 0.139), kg = 0.40 },
    carenagem_de_7 = { arq = 'p500_destroco_carenagem_de_7.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.604, 0.367, 1.462), h = vec3(0.174, 0.171, 0.034), kg = 0.40 },
    carenagem_de_8 = { arq = 'p500_destroco_carenagem_de_8.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.794, 0.568, 1.502), h = vec3(0.131, 0.122, 0.120), kg = 0.40 },
    carenagem_de_9 = { arq = 'p500_destroco_carenagem_de_9.kn5', piv = vec3(0.9250, 0.7232, 1.1952), c = vec3(0.604, 0.618, 1.039), h = vec3(0.174, 0.065, 0.187), kg = 0.40 },
    carenagem_te_0 = { arq = 'p500_destroco_carenagem_te_0.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.794, 0.315, -1.637), h = vec3(0.131, 0.123, 0.044), kg = 0.50 },
    carenagem_te_1 = { arq = 'p500_destroco_carenagem_te_1.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.604, 0.649, -1.377), h = vec3(0.174, 0.064, 0.157), kg = 0.50 },
    carenagem_te_2 = { arq = 'p500_destroco_carenagem_te_2.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.604, 0.405, -0.913), h = vec3(0.174, 0.199, 0.051), kg = 0.50 },
    carenagem_te_3 = { arq = 'p500_destroco_carenagem_te_3.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.794, 0.682, -1.124), h = vec3(0.131, 0.081, 0.190), kg = 0.50 },
    carenagem_te_4 = { arq = 'p500_destroco_carenagem_te_4.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.546, 0.638, -1.082), h = vec3(0.116, 0.075, 0.152), kg = 0.50 },
    carenagem_te_5 = { arq = 'p500_destroco_carenagem_te_5.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.794, 0.622, -0.865), h = vec3(0.131, 0.128, 0.134), kg = 0.50 },
    carenagem_te_6 = { arq = 'p500_destroco_carenagem_te_6.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.794, 0.703, -1.394), h = vec3(0.131, 0.059, 0.139), kg = 0.50 },
    carenagem_te_7 = { arq = 'p500_destroco_carenagem_te_7.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.604, 0.409, -1.571), h = vec3(0.174, 0.190, 0.049), kg = 0.50 },
    carenagem_te_8 = { arq = 'p500_destroco_carenagem_te_8.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.794, 0.365, -0.812), h = vec3(0.131, 0.191, 0.091), kg = 0.50 },
    carenagem_te_9 = { arq = 'p500_destroco_carenagem_te_9.kn5', piv = vec3(0.9250, 0.7634, -1.2010), c = vec3(0.736, 0.568, -1.568), h = vec3(0.189, 0.175, 0.112), kg = 0.50 },
    carenagem_dd_0 = { arq = 'p500_destroco_carenagem_dd_0.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.546, 0.307, 1.481), h = vec3(0.116, 0.111, 0.015), kg = 0.40 },
    carenagem_dd_1 = { arq = 'p500_destroco_carenagem_dd_1.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.604, 0.362, 0.801), h = vec3(0.174, 0.155, 0.028), kg = 0.40 },
    carenagem_dd_2 = { arq = 'p500_destroco_carenagem_dd_2.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.604, 0.668, 1.132), h = vec3(0.174, 0.015, 0.138), kg = 0.40 },
    carenagem_dd_3 = { arq = 'p500_destroco_carenagem_dd_3.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.604, 0.525, 1.372), h = vec3(0.174, 0.140, 0.120), kg = 0.40 },
    carenagem_dd_4 = { arq = 'p500_destroco_carenagem_dd_4.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.736, 0.371, 1.517), h = vec3(0.189, 0.204, 0.111), kg = 0.40 },
    carenagem_dd_5 = { arq = 'p500_destroco_carenagem_dd_5.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.604, 0.577, 0.912), h = vec3(0.174, 0.087, 0.101), kg = 0.40 },
    carenagem_dd_6 = { arq = 'p500_destroco_carenagem_dd_6.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.794, 0.602, 1.450), h = vec3(0.131, 0.115, 0.164), kg = 0.40 },
    carenagem_dd_7 = { arq = 'p500_destroco_carenagem_dd_7.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.794, 0.674, 1.130), h = vec3(0.131, 0.049, 0.231), kg = 0.40 },
    carenagem_dd_8 = { arq = 'p500_destroco_carenagem_dd_8.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.794, 0.360, 0.798), h = vec3(0.131, 0.177, 0.035), kg = 0.40 },
    carenagem_dd_9 = { arq = 'p500_destroco_carenagem_dd_9.kn5', piv = vec3(-0.9250, 0.7232, 1.1952), c = vec3(-0.794, 0.590, 0.871), h = vec3(0.131, 0.126, 0.108), kg = 0.40 },
    carenagem_td_0 = { arq = 'p500_destroco_carenagem_td_0.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.604, 0.675, -1.150), h = vec3(0.174, 0.038, 0.144), kg = 0.50 },
    carenagem_td_1 = { arq = 'p500_destroco_carenagem_td_1.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.794, 0.358, -1.636), h = vec3(0.131, 0.167, 0.045), kg = 0.50 },
    carenagem_td_2 = { arq = 'p500_destroco_carenagem_td_2.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.852, 0.352, -0.807), h = vec3(0.073, 0.178, 0.086), kg = 0.50 },
    carenagem_td_3 = { arq = 'p500_destroco_carenagem_td_3.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.794, 0.579, -0.914), h = vec3(0.131, 0.179, 0.186), kg = 0.50 },
    carenagem_td_4 = { arq = 'p500_destroco_carenagem_td_4.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.794, 0.721, -1.213), h = vec3(0.131, 0.042, 0.180), kg = 0.50 },
    carenagem_td_5 = { arq = 'p500_destroco_carenagem_td_5.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.794, 0.600, -1.520), h = vec3(0.131, 0.149, 0.156), kg = 0.50 },
    carenagem_td_6 = { arq = 'p500_destroco_carenagem_td_6.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.604, 0.591, -0.978), h = vec3(0.174, 0.079, 0.078), kg = 0.50 },
    carenagem_td_7 = { arq = 'p500_destroco_carenagem_td_7.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.634, 0.656, -1.427), h = vec3(0.204, 0.106, 0.134), kg = 0.50 },
    carenagem_td_8 = { arq = 'p500_destroco_carenagem_td_8.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.604, 0.369, -0.888), h = vec3(0.174, 0.163, 0.025), kg = 0.50 },
    carenagem_td_9 = { arq = 'p500_destroco_carenagem_td_9.kn5', piv = vec3(-0.9250, 0.7634, -1.2010), c = vec3(-0.604, 0.397, -1.580), h = vec3(0.174, 0.179, 0.040), kg = 0.50 },
    saia_e_0 = { arq = 'p500_destroco_saia_e_0.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, 0.681), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_e_1 = { arq = 'p500_destroco_saia_e_1.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, -0.424), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_e_2 = { arq = 'p500_destroco_saia_e_2.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, 0.313), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_e_3 = { arq = 'p500_destroco_saia_e_3.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, -0.659), h = vec3(0.061, 0.080, 0.142), kg = 0.30 },
    saia_e_4 = { arq = 'p500_destroco_saia_e_4.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, -0.516), h = vec3(0.061, 0.080, 0.185), kg = 0.30 },
    saia_e_5 = { arq = 'p500_destroco_saia_e_5.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, 0.128), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_e_6 = { arq = 'p500_destroco_saia_e_6.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, -0.240), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_e_7 = { arq = 'p500_destroco_saia_e_7.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, -0.056), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_e_8 = { arq = 'p500_destroco_saia_e_8.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, 0.497), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_e_9 = { arq = 'p500_destroco_saia_e_9.kn5', piv = vec3(0.9120, 0.2350, -0.0130), c = vec3(0.852, 0.155, 0.497), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_d_0 = { arq = 'p500_destroco_saia_d_0.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, -0.516), h = vec3(0.061, 0.080, 0.185), kg = 0.30 },
    saia_d_1 = { arq = 'p500_destroco_saia_d_1.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, 0.681), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_d_2 = { arq = 'p500_destroco_saia_d_2.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, 0.128), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_d_3 = { arq = 'p500_destroco_saia_d_3.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, 0.313), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_d_4 = { arq = 'p500_destroco_saia_d_4.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, -0.240), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_d_5 = { arq = 'p500_destroco_saia_d_5.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, 0.036), h = vec3(0.061, 0.080, 0.185), kg = 0.30 },
    saia_d_6 = { arq = 'p500_destroco_saia_d_6.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, 0.405), h = vec3(0.061, 0.080, 0.186), kg = 0.30 },
    saia_d_7 = { arq = 'p500_destroco_saia_d_7.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, -0.240), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_d_8 = { arq = 'p500_destroco_saia_d_8.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, -0.659), h = vec3(0.061, 0.080, 0.142), kg = 0.30 },
    saia_d_9 = { arq = 'p500_destroco_saia_d_9.kn5', piv = vec3(-0.9120, 0.2350, -0.0130), c = vec3(-0.852, 0.155, 0.589), h = vec3(0.061, 0.080, 0.186), kg = 0.30 },
    capo_0 = { arq = 'p500_destroco_capo_0.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(0.195, 0.755, 1.605), h = vec3(0.258, 0.111, 0.245), kg = 1.00 },
    capo_1 = { arq = 'p500_destroco_capo_1.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(0.052, 0.890, 1.091), h = vec3(0.322, 0.024, 0.222), kg = 1.00 },
    capo_2 = { arq = 'p500_destroco_capo_2.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(-0.374, 0.760, 1.596), h = vec3(0.311, 0.099, 0.236), kg = 1.00 },
    capo_3 = { arq = 'p500_destroco_capo_3.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(-0.516, 0.847, 1.307), h = vec3(0.171, 0.044, 0.250), kg = 1.00 },
    capo_4 = { arq = 'p500_destroco_capo_4.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(-0.318, 0.889, 1.072), h = vec3(0.371, 0.024, 0.204), kg = 1.00 },
    capo_5 = { arq = 'p500_destroco_capo_5.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(0.419, 0.857, 1.311), h = vec3(0.266, 0.032, 0.175), kg = 1.00 },
    capo_6 = { arq = 'p500_destroco_capo_6.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(0.450, 0.876, 1.115), h = vec3(0.240, 0.037, 0.245), kg = 1.00 },
    capo_7 = { arq = 'p500_destroco_capo_7.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(-0.180, 0.740, 1.695), h = vec3(0.238, 0.097, 0.156), kg = 1.00 },
    capo_8 = { arq = 'p500_destroco_capo_8.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(0.501, 0.756, 1.629), h = vec3(0.180, 0.088, 0.200), kg = 1.00 },
    capo_9 = { arq = 'p500_destroco_capo_9.kn5', piv = vec3(0.0000, 0.9028, 0.8750), c = vec3(-0.096, 0.860, 1.351), h = vec3(0.249, 0.035, 0.189), kg = 1.00 },
    espelho_e_0 = { arq = 'p500_destroco_espelho_e_0.kn5', piv = vec3(0.7786, 0.9302, 0.6375), c = vec3(0.840, 0.957, 0.552), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_e_1 = { arq = 'p500_destroco_espelho_e_1.kn5', piv = vec3(0.7786, 0.9302, 0.6375), c = vec3(0.780, 0.920, 0.604), h = vec3(0.032, 0.029, 0.051), kg = 0.40 },
    espelho_e_2 = { arq = 'p500_destroco_espelho_e_2.kn5', piv = vec3(0.7786, 0.9302, 0.6375), c = vec3(0.840, 0.957, 0.514), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    espelho_d_0 = { arq = 'p500_destroco_espelho_d_0.kn5', piv = vec3(-0.7786, 0.9302, 0.6375), c = vec3(-0.840, 0.957, 0.552), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_d_1 = { arq = 'p500_destroco_espelho_d_1.kn5', piv = vec3(-0.7786, 0.9302, 0.6375), c = vec3(-0.780, 0.920, 0.604), h = vec3(0.032, 0.029, 0.051), kg = 0.40 },
    espelho_d_2 = { arq = 'p500_destroco_espelho_d_2.kn5', piv = vec3(-0.7786, 0.9302, 0.6375), c = vec3(-0.840, 0.957, 0.514), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    asa_0 = { arq = 'p500_destroco_asa_0.kn5', piv = vec3(0.0000, 1.2744, -1.7839), c = vec3(-0.214, 1.265, -1.709), h = vec3(0.142, 0.023, 0.124), kg = 0.70 },
    asa_1 = { arq = 'p500_destroco_asa_1.kn5', piv = vec3(0.0000, 1.2744, -1.7839), c = vec3(0.392, 1.269, -1.748), h = vec3(0.178, 0.027, 0.163), kg = 0.70 },
    asa_2 = { arq = 'p500_destroco_asa_2.kn5', piv = vec3(0.0000, 1.2744, -1.7839), c = vec3(-0.427, 1.269, -1.747), h = vec3(0.142, 0.027, 0.162), kg = 0.70 },
    asa_3 = { arq = 'p500_destroco_asa_3.kn5', piv = vec3(0.0000, 1.2744, -1.7839), c = vec3(0.071, 1.267, -1.729), h = vec3(0.214, 0.025, 0.144), kg = 0.70 },
    asa_4 = { arq = 'p500_destroco_asa_4.kn5', piv = vec3(0.0000, 1.2744, -1.7839), c = vec3(0.214, 1.289, -1.864), h = vec3(0.214, 0.045, 0.120), kg = 0.70 },
    asa_5 = { arq = 'p500_destroco_asa_5.kn5', piv = vec3(0.0000, 1.2744, -1.7839), c = vec3(0.463, 1.291, -1.866), h = vec3(0.107, 0.043, 0.118), kg = 0.70 },
    asa_6 = { arq = 'p500_destroco_asa_6.kn5', piv = vec3(0.0000, 1.2744, -1.7839), c = vec3(-0.036, 1.295, -1.906), h = vec3(0.107, 0.039, 0.077), kg = 0.70 },
    asa_7 = { arq = 'p500_destroco_asa_7.kn5', piv = vec3(0.0000, 1.2744, -1.7839), c = vec3(-0.356, 1.289, -1.840), h = vec3(0.214, 0.045, 0.143), kg = 0.70 },
    asa_8 = { arq = 'p500_destroco_asa_8.kn5', piv = vec3(0.0000, 1.2986, -1.4132), c = vec3(0.575, 1.266, -1.790), h = vec3(0.010, 0.094, 0.285), kg = 0.70 },
    asa_9 = { arq = 'p500_destroco_asa_9.kn5', piv = vec3(0.0000, 1.2986, -1.4132), c = vec3(-0.575, 1.266, -1.790), h = vec3(0.010, 0.094, 0.285), kg = 0.70 },
  },
  cj_pulo_500_v0939_detritos10 = {
    parachoque_d_0 = { arq = 'p500_destroco_parachoque_d_0.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(-0.405, 0.479, 1.653), h = vec3(0.237, 0.148, 0.150), kg = 0.80 },
    parachoque_d_1 = { arq = 'p500_destroco_parachoque_d_1.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(0.613, 0.242, 1.644), h = vec3(0.193, 0.114, 0.135), kg = 0.80 },
    parachoque_d_2 = { arq = 'p500_destroco_parachoque_d_2.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(-0.662, 0.404, 1.635), h = vec3(0.146, 0.264, 0.125), kg = 0.80 },
    parachoque_d_3 = { arq = 'p500_destroco_parachoque_d_3.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(0.060, 0.267, 1.659), h = vec3(0.210, 0.139, 0.147), kg = 0.80 },
    parachoque_d_4 = { arq = 'p500_destroco_parachoque_d_4.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(0.355, 0.465, 1.654), h = vec3(0.259, 0.165, 0.151), kg = 0.80 },
    parachoque_d_5 = { arq = 'p500_destroco_parachoque_d_5.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(0.327, 0.266, 1.657), h = vec3(0.210, 0.138, 0.147), kg = 0.80 },
    parachoque_d_6 = { arq = 'p500_destroco_parachoque_d_6.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(0.655, 0.479, 1.641), h = vec3(0.153, 0.189, 0.131), kg = 0.80 },
    parachoque_d_7 = { arq = 'p500_destroco_parachoque_d_7.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(-0.026, 0.497, 1.742), h = vec3(0.260, 0.133, 0.064), kg = 0.80 },
    parachoque_d_8 = { arq = 'p500_destroco_parachoque_d_8.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(-0.538, 0.274, 1.649), h = vec3(0.194, 0.146, 0.139), kg = 0.80 },
    parachoque_d_9 = { arq = 'p500_destroco_parachoque_d_9.kn5', piv = vec3(0.0000, 0.3995, 1.8030), c = vec3(-0.241, 0.275, 1.659), h = vec3(0.241, 0.148, 0.147), kg = 0.80 },
    parachoque_t_0 = { arq = 'p500_destroco_parachoque_t_0.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(0.590, 0.545, -1.731), h = vec3(0.220, 0.146, 0.097), kg = 0.80 },
    parachoque_t_1 = { arq = 'p500_destroco_parachoque_t_1.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(-0.452, 0.524, -1.771), h = vec3(0.198, 0.153, 0.058), kg = 0.80 },
    parachoque_t_2 = { arq = 'p500_destroco_parachoque_t_2.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(0.355, 0.348, -1.732), h = vec3(0.180, 0.186, 0.097), kg = 0.80 },
    parachoque_t_3 = { arq = 'p500_destroco_parachoque_t_3.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(0.260, 0.532, -1.757), h = vec3(0.207, 0.146, 0.072), kg = 0.80 },
    parachoque_t_4 = { arq = 'p500_destroco_parachoque_t_4.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(-0.684, 0.493, -1.725), h = vec3(0.125, 0.198, 0.091), kg = 0.80 },
    parachoque_t_5 = { arq = 'p500_destroco_parachoque_t_5.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(-0.078, 0.482, -1.743), h = vec3(0.273, 0.195, 0.086), kg = 0.80 },
    parachoque_t_6 = { arq = 'p500_destroco_parachoque_t_6.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(0.624, 0.348, -1.730), h = vec3(0.186, 0.186, 0.096), kg = 0.80 },
    parachoque_t_7 = { arq = 'p500_destroco_parachoque_t_7.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(-0.299, 0.344, -1.731), h = vec3(0.235, 0.180, 0.098), kg = 0.80 },
    parachoque_t_8 = { arq = 'p500_destroco_parachoque_t_8.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(0.067, 0.316, -1.707), h = vec3(0.222, 0.153, 0.073), kg = 0.80 },
    parachoque_t_9 = { arq = 'p500_destroco_parachoque_t_9.kn5', piv = vec3(0.0000, 0.4277, -1.8265), c = vec3(-0.625, 0.283, -1.727), h = vec3(0.181, 0.120, 0.093), kg = 0.80 },
    splitter_0 = { arq = 'p500_destroco_splitter_0.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(-0.174, 0.078, 1.762), h = vec3(0.264, 0.010, 0.121), kg = 0.60 },
    splitter_1 = { arq = 'p500_destroco_splitter_1.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(0.780, 0.266, 1.545), h = vec3(0.120, 0.194, 0.123), kg = 0.60 },
    splitter_2 = { arq = 'p500_destroco_splitter_2.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(-0.641, 0.078, 1.614), h = vec3(0.259, 0.010, 0.192), kg = 0.60 },
    splitter_3 = { arq = 'p500_destroco_splitter_3.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(0.564, 0.078, 1.642), h = vec3(0.334, 0.010, 0.219), kg = 0.60 },
    splitter_4 = { arq = 'p500_destroco_splitter_4.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(-0.144, 0.078, 1.551), h = vec3(0.188, 0.010, 0.128), kg = 0.60 },
    splitter_5 = { arq = 'p500_destroco_splitter_5.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(-0.811, 0.273, 1.585), h = vec3(0.065, 0.188, 0.082), kg = 0.60 },
    splitter_6 = { arq = 'p500_destroco_splitter_6.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(-0.422, 0.078, 1.717), h = vec3(0.253, 0.010, 0.157), kg = 0.60 },
    splitter_7 = { arq = 'p500_destroco_splitter_7.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(-0.320, 0.078, 1.537), h = vec3(0.151, 0.010, 0.115), kg = 0.60 },
    splitter_8 = { arq = 'p500_destroco_splitter_8.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(0.201, 0.078, 1.717), h = vec3(0.339, 0.010, 0.165), kg = 0.60 },
    splitter_9 = { arq = 'p500_destroco_splitter_9.kn5', piv = vec3(0.0000, 0.0850, 1.4375), c = vec3(0.213, 0.078, 1.541), h = vec3(0.258, 0.010, 0.119), kg = 0.60 },
    difusor_0 = { arq = 'p500_destroco_difusor_0.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(-0.585, 0.195, -1.697), h = vec3(0.065, 0.095, 0.155), kg = 0.60 },
    difusor_1 = { arq = 'p500_destroco_difusor_1.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(0.580, 0.249, -1.757), h = vec3(0.070, 0.149, 0.095), kg = 0.60 },
    difusor_2 = { arq = 'p500_destroco_difusor_2.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(-0.352, 0.296, -1.719), h = vec3(0.177, 0.196, 0.134), kg = 0.60 },
    difusor_3 = { arq = 'p500_destroco_difusor_3.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(0.073, 0.377, -1.744), h = vec3(0.160, 0.129, 0.091), kg = 0.60 },
    difusor_4 = { arq = 'p500_destroco_difusor_4.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(0.229, 0.303, -1.752), h = vec3(0.141, 0.203, 0.100), kg = 0.60 },
    difusor_5 = { arq = 'p500_destroco_difusor_5.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(0.580, 0.167, -1.562), h = vec3(0.070, 0.067, 0.210), kg = 0.60 },
    difusor_6 = { arq = 'p500_destroco_difusor_6.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(-0.168, 0.377, -1.744), h = vec3(0.168, 0.129, 0.091), kg = 0.60 },
    difusor_7 = { arq = 'p500_destroco_difusor_7.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(-0.440, 0.140, -1.508), h = vec3(0.090, 0.040, 0.155), kg = 0.60 },
    difusor_8 = { arq = 'p500_destroco_difusor_8.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(-0.580, 0.286, -1.785), h = vec3(0.070, 0.112, 0.067), kg = 0.60 },
    difusor_9 = { arq = 'p500_destroco_difusor_9.kn5', piv = vec3(0.0000, 0.2600, -1.6525), c = vec3(0.360, 0.147, -1.562), h = vec3(0.010, 0.047, 0.210), kg = 0.60 },
    carenagem_de_0 = { arq = 'p500_destroco_carenagem_de_0.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.604, 0.405, 0.885), h = vec3(0.174, 0.198, 0.063), kg = 0.40 },
    carenagem_de_1 = { arq = 'p500_destroco_carenagem_de_1.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.794, 0.556, 1.510), h = vec3(0.131, 0.188, 0.135), kg = 0.40 },
    carenagem_de_2 = { arq = 'p500_destroco_carenagem_de_2.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.736, 0.309, 1.579), h = vec3(0.189, 0.153, 0.066), kg = 0.40 },
    carenagem_de_3 = { arq = 'p500_destroco_carenagem_de_3.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.794, 0.676, 1.019), h = vec3(0.131, 0.073, 0.171), kg = 0.40 },
    carenagem_de_4 = { arq = 'p500_destroco_carenagem_de_4.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.604, 0.576, 1.343), h = vec3(0.174, 0.106, 0.173), kg = 0.40 },
    carenagem_de_5 = { arq = 'p500_destroco_carenagem_de_5.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.736, 0.323, 0.828), h = vec3(0.189, 0.150, 0.023), kg = 0.40 },
    carenagem_de_6 = { arq = 'p500_destroco_carenagem_de_6.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.794, 0.682, 1.261), h = vec3(0.131, 0.068, 0.163), kg = 0.40 },
    carenagem_de_7 = { arq = 'p500_destroco_carenagem_de_7.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.604, 0.625, 1.055), h = vec3(0.174, 0.058, 0.143), kg = 0.40 },
    carenagem_de_8 = { arq = 'p500_destroco_carenagem_de_8.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.546, 0.342, 1.524), h = vec3(0.116, 0.147, 0.020), kg = 0.40 },
    carenagem_de_9 = { arq = 'p500_destroco_carenagem_de_9.kn5', piv = vec3(0.9250, 0.7500, 1.2252), c = vec3(0.794, 0.575, 0.960), h = vec3(0.131, 0.146, 0.154), kg = 0.40 },
    carenagem_te_0 = { arq = 'p500_destroco_carenagem_te_0.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.794, 0.342, -1.621), h = vec3(0.131, 0.161, 0.044), kg = 0.50 },
    carenagem_te_1 = { arq = 'p500_destroco_carenagem_te_1.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.794, 0.704, -1.000), h = vec3(0.131, 0.084, 0.159), kg = 0.50 },
    carenagem_te_2 = { arq = 'p500_destroco_carenagem_te_2.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.736, 0.721, -1.276), h = vec3(0.189, 0.069, 0.191), kg = 0.50 },
    carenagem_te_3 = { arq = 'p500_destroco_carenagem_te_3.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.604, 0.628, -1.059), h = vec3(0.174, 0.086, 0.159), kg = 0.50 },
    carenagem_te_4 = { arq = 'p500_destroco_carenagem_te_4.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.794, 0.313, -0.806), h = vec3(0.131, 0.150, 0.071), kg = 0.50 },
    carenagem_te_5 = { arq = 'p500_destroco_carenagem_te_5.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.546, 0.659, -1.352), h = vec3(0.116, 0.055, 0.149), kg = 0.50 },
    carenagem_te_6 = { arq = 'p500_destroco_carenagem_te_6.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.794, 0.623, -1.519), h = vec3(0.131, 0.156, 0.143), kg = 0.50 },
    carenagem_te_7 = { arq = 'p500_destroco_carenagem_te_7.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.604, 0.386, -0.881), h = vec3(0.174, 0.180, 0.036), kg = 0.50 },
    carenagem_te_8 = { arq = 'p500_destroco_carenagem_te_8.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.604, 0.423, -1.539), h = vec3(0.174, 0.205, 0.065), kg = 0.50 },
    carenagem_te_9 = { arq = 'p500_destroco_carenagem_te_9.kn5', piv = vec3(0.9250, 0.7902, -1.1995), c = vec3(0.794, 0.566, -0.860), h = vec3(0.131, 0.186, 0.123), kg = 0.50 },
    carenagem_dd_0 = { arq = 'p500_destroco_carenagem_dd_0.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.794, 0.578, 1.541), h = vec3(0.131, 0.146, 0.102), kg = 0.40 },
    carenagem_dd_1 = { arq = 'p500_destroco_carenagem_dd_1.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.604, 0.376, 1.503), h = vec3(0.174, 0.181, 0.041), kg = 0.40 },
    carenagem_dd_2 = { arq = 'p500_destroco_carenagem_dd_2.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.794, 0.642, 0.998), h = vec3(0.131, 0.108, 0.192), kg = 0.40 },
    carenagem_dd_3 = { arq = 'p500_destroco_carenagem_dd_3.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.736, 0.654, 1.335), h = vec3(0.189, 0.096, 0.210), kg = 0.40 },
    carenagem_dd_4 = { arq = 'p500_destroco_carenagem_dd_4.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.604, 0.586, 1.043), h = vec3(0.174, 0.096, 0.184), kg = 0.40 },
    carenagem_dd_5 = { arq = 'p500_destroco_carenagem_dd_5.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.604, 0.358, 0.846), h = vec3(0.174, 0.151, 0.025), kg = 0.40 },
    carenagem_dd_6 = { arq = 'p500_destroco_carenagem_dd_6.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.546, 0.616, 1.337), h = vec3(0.116, 0.066, 0.130), kg = 0.40 },
    carenagem_dd_7 = { arq = 'p500_destroco_carenagem_dd_7.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.794, 0.323, 1.574), h = vec3(0.131, 0.167, 0.071), kg = 0.40 },
    carenagem_dd_8 = { arq = 'p500_destroco_carenagem_dd_8.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.794, 0.551, 0.870), h = vec3(0.131, 0.122, 0.064), kg = 0.40 },
    carenagem_dd_9 = { arq = 'p500_destroco_carenagem_dd_9.kn5', piv = vec3(-0.9250, 0.7500, 1.2252), c = vec3(-0.794, 0.321, 0.828), h = vec3(0.131, 0.148, 0.023), kg = 0.40 },
    carenagem_td_0 = { arq = 'p500_destroco_carenagem_td_0.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.736, 0.709, -1.314), h = vec3(0.189, 0.081, 0.194), kg = 0.50 },
    carenagem_td_1 = { arq = 'p500_destroco_carenagem_td_1.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.794, 0.631, -1.541), h = vec3(0.131, 0.143, 0.118), kg = 0.50 },
    carenagem_td_2 = { arq = 'p500_destroco_carenagem_td_2.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.794, 0.300, -0.806), h = vec3(0.131, 0.138, 0.071), kg = 0.50 },
    carenagem_td_3 = { arq = 'p500_destroco_carenagem_td_3.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.546, 0.381, -1.575), h = vec3(0.116, 0.162, 0.029), kg = 0.50 },
    carenagem_td_4 = { arq = 'p500_destroco_carenagem_td_4.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.604, 0.630, -1.061), h = vec3(0.174, 0.084, 0.157), kg = 0.50 },
    carenagem_td_5 = { arq = 'p500_destroco_carenagem_td_5.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.546, 0.386, -0.881), h = vec3(0.116, 0.180, 0.036), kg = 0.50 },
    carenagem_td_6 = { arq = 'p500_destroco_carenagem_td_6.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.604, 0.619, -1.389), h = vec3(0.174, 0.095, 0.171), kg = 0.50 },
    carenagem_td_7 = { arq = 'p500_destroco_carenagem_td_7.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.794, 0.721, -1.061), h = vec3(0.131, 0.069, 0.155), kg = 0.50 },
    carenagem_td_8 = { arq = 'p500_destroco_carenagem_td_8.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.736, 0.571, -0.892), h = vec3(0.189, 0.209, 0.156), kg = 0.50 },
    carenagem_td_9 = { arq = 'p500_destroco_carenagem_td_9.kn5', piv = vec3(-0.9250, 0.7902, -1.1995), c = vec3(-0.794, 0.365, -1.613), h = vec3(0.131, 0.184, 0.051), kg = 0.50 },
    saia_e_0 = { arq = 'p500_destroco_saia_e_0.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, 0.722), h = vec3(0.061, 0.080, 0.096), kg = 0.30 },
    saia_e_1 = { arq = 'p500_destroco_saia_e_1.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, -0.215), h = vec3(0.061, 0.080, 0.095), kg = 0.30 },
    saia_e_2 = { arq = 'p500_destroco_saia_e_2.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, -0.403), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_e_3 = { arq = 'p500_destroco_saia_e_3.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, 0.347), h = vec3(0.061, 0.080, 0.095), kg = 0.30 },
    saia_e_4 = { arq = 'p500_destroco_saia_e_4.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, 0.253), h = vec3(0.061, 0.080, 0.189), kg = 0.30 },
    saia_e_5 = { arq = 'p500_destroco_saia_e_5.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, -0.590), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_e_6 = { arq = 'p500_destroco_saia_e_6.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, 0.066), h = vec3(0.061, 0.080, 0.189), kg = 0.30 },
    saia_e_7 = { arq = 'p500_destroco_saia_e_7.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, 0.534), h = vec3(0.061, 0.080, 0.095), kg = 0.30 },
    saia_e_8 = { arq = 'p500_destroco_saia_e_8.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.851, 0.155, -0.733), h = vec3(0.061, 0.080, 0.051), kg = 0.30 },
    saia_e_9 = { arq = 'p500_destroco_saia_e_9.kn5', piv = vec3(0.9120, 0.2350, 0.0165), c = vec3(0.852, 0.155, -0.215), h = vec3(0.061, 0.080, 0.095), kg = 0.30 },
    saia_d_0 = { arq = 'p500_destroco_saia_d_0.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, -0.497), h = vec3(0.061, 0.080, 0.188), kg = 0.30 },
    saia_d_1 = { arq = 'p500_destroco_saia_d_1.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, 0.722), h = vec3(0.061, 0.080, 0.096), kg = 0.30 },
    saia_d_2 = { arq = 'p500_destroco_saia_d_2.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, 0.347), h = vec3(0.061, 0.080, 0.095), kg = 0.30 },
    saia_d_3 = { arq = 'p500_destroco_saia_d_3.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, 0.253), h = vec3(0.061, 0.080, 0.189), kg = 0.30 },
    saia_d_4 = { arq = 'p500_destroco_saia_d_4.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, -0.215), h = vec3(0.061, 0.080, 0.095), kg = 0.30 },
    saia_d_5 = { arq = 'p500_destroco_saia_d_5.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, -0.028), h = vec3(0.061, 0.080, 0.095), kg = 0.30 },
    saia_d_6 = { arq = 'p500_destroco_saia_d_6.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, 0.626), h = vec3(0.061, 0.080, 0.187), kg = 0.30 },
    saia_d_7 = { arq = 'p500_destroco_saia_d_7.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, -0.403), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_d_8 = { arq = 'p500_destroco_saia_d_8.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, -0.640), h = vec3(0.061, 0.080, 0.144), kg = 0.30 },
    saia_d_9 = { arq = 'p500_destroco_saia_d_9.kn5', piv = vec3(-0.9120, 0.2350, 0.0165), c = vec3(-0.852, 0.155, 0.159), h = vec3(0.061, 0.080, 0.095), kg = 0.30 },
    capo_0 = { arq = 'p500_destroco_capo_0.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(0.411, 0.837, 1.322), h = vec3(0.275, 0.046, 0.210), kg = 1.00 },
    capo_1 = { arq = 'p500_destroco_capo_1.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(0.127, 0.877, 1.146), h = vec3(0.249, 0.032, 0.233), kg = 1.00 },
    capo_2 = { arq = 'p500_destroco_capo_2.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(0.477, 0.744, 1.560), h = vec3(0.209, 0.096, 0.197), kg = 1.00 },
    capo_3 = { arq = 'p500_destroco_capo_3.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(-0.199, 0.741, 1.594), h = vec3(0.238, 0.103, 0.174), kg = 1.00 },
    capo_4 = { arq = 'p500_destroco_capo_4.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(-0.431, 0.879, 1.084), h = vec3(0.259, 0.030, 0.171), kg = 1.00 },
    capo_5 = { arq = 'p500_destroco_capo_5.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(-0.509, 0.738, 1.598), h = vec3(0.173, 0.083, 0.151), kg = 1.00 },
    capo_6 = { arq = 'p500_destroco_capo_6.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(-0.454, 0.831, 1.357), h = vec3(0.229, 0.048, 0.197), kg = 1.00 },
    capo_7 = { arq = 'p500_destroco_capo_7.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(-0.120, 0.866, 1.172), h = vec3(0.257, 0.042, 0.260), kg = 1.00 },
    capo_8 = { arq = 'p500_destroco_capo_8.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(0.175, 0.744, 1.567), h = vec3(0.175, 0.109, 0.201), kg = 1.00 },
    capo_9 = { arq = 'p500_destroco_capo_9.kn5', piv = vec3(0.0000, 0.8974, 0.9175), c = vec3(0.451, 0.883, 1.048), h = vec3(0.240, 0.025, 0.135), kg = 1.00 },
    espelho_e_0 = { arq = 'p500_destroco_espelho_e_0.kn5', piv = vec3(0.7784, 0.9302, 0.7200), c = vec3(0.840, 0.957, 0.635), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_e_1 = { arq = 'p500_destroco_espelho_e_1.kn5', piv = vec3(0.7784, 0.9302, 0.7200), c = vec3(0.780, 0.920, 0.687), h = vec3(0.032, 0.029, 0.051), kg = 0.40 },
    espelho_e_2 = { arq = 'p500_destroco_espelho_e_2.kn5', piv = vec3(0.7784, 0.9302, 0.7200), c = vec3(0.840, 0.957, 0.597), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    espelho_d_0 = { arq = 'p500_destroco_espelho_d_0.kn5', piv = vec3(-0.7785, 0.9302, 0.7200), c = vec3(-0.840, 0.957, 0.635), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_d_1 = { arq = 'p500_destroco_espelho_d_1.kn5', piv = vec3(-0.7785, 0.9302, 0.7200), c = vec3(-0.780, 0.920, 0.687), h = vec3(0.032, 0.029, 0.051), kg = 0.40 },
    espelho_d_2 = { arq = 'p500_destroco_espelho_d_2.kn5', piv = vec3(-0.7785, 0.9302, 0.7200), c = vec3(-0.840, 0.957, 0.597), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    asa_0 = { arq = 'p500_destroco_asa_0.kn5', piv = vec3(0.0000, 1.2866, -1.6399), c = vec3(0.000, 1.274, -1.589), h = vec3(0.142, 0.018, 0.087), kg = 0.70 },
    asa_1 = { arq = 'p500_destroco_asa_1.kn5', piv = vec3(0.0000, 1.2866, -1.6399), c = vec3(0.427, 1.278, -1.603), h = vec3(0.142, 0.022, 0.101), kg = 0.70 },
    asa_2 = { arq = 'p500_destroco_asa_2.kn5', piv = vec3(0.0000, 1.2866, -1.6399), c = vec3(-0.392, 1.300, -1.643), h = vec3(0.178, 0.044, 0.136), kg = 0.70 },
    asa_3 = { arq = 'p500_destroco_asa_3.kn5', piv = vec3(0.0000, 1.2866, -1.6399), c = vec3(0.214, 1.300, -1.640), h = vec3(0.214, 0.044, 0.138), kg = 0.70 },
    asa_4 = { arq = 'p500_destroco_asa_4.kn5', piv = vec3(0.0000, 1.2866, -1.6399), c = vec3(-0.071, 1.305, -1.709), h = vec3(0.214, 0.039, 0.069), kg = 0.70 },
    asa_5 = { arq = 'p500_destroco_asa_5.kn5', piv = vec3(0.0000, 1.2866, -1.6399), c = vec3(-0.142, 1.281, -1.616), h = vec3(0.142, 0.025, 0.113), kg = 0.70 },
    asa_6 = { arq = 'p500_destroco_asa_6.kn5', piv = vec3(0.0000, 1.2866, -1.6399), c = vec3(-0.392, 1.274, -1.574), h = vec3(0.178, 0.018, 0.072), kg = 0.70 },
    asa_7 = { arq = 'p500_destroco_asa_7.kn5', piv = vec3(0.0000, 1.2866, -1.6399), c = vec3(0.427, 1.300, -1.669), h = vec3(0.142, 0.044, 0.110), kg = 0.70 },
    asa_8 = { arq = 'p500_destroco_asa_8.kn5', piv = vec3(0.0000, 1.3102, -1.3272), c = vec3(0.575, 1.261, -1.673), h = vec3(0.010, 0.089, 0.250), kg = 0.70 },
    asa_9 = { arq = 'p500_destroco_asa_9.kn5', piv = vec3(0.0000, 1.3102, -1.3272), c = vec3(-0.575, 1.261, -1.673), h = vec3(0.010, 0.089, 0.250), kg = 0.70 },
  },
  cj_quadro_500_v0939_detritos10 = {
    parachoque_d_0 = { arq = 'p500_destroco_parachoque_d_0.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(0.100, 0.239, 1.764), h = vec3(0.272, 0.111, 0.145), kg = 0.80 },
    parachoque_d_1 = { arq = 'p500_destroco_parachoque_d_1.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(-0.679, 0.483, 1.763), h = vec3(0.128, 0.190, 0.144), kg = 0.80 },
    parachoque_d_2 = { arq = 'p500_destroco_parachoque_d_2.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(-0.062, 0.449, 1.840), h = vec3(0.223, 0.210, 0.069), kg = 0.80 },
    parachoque_d_3 = { arq = 'p500_destroco_parachoque_d_3.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(-0.297, 0.251, 1.764), h = vec3(0.240, 0.123, 0.145), kg = 0.80 },
    parachoque_d_4 = { arq = 'p500_destroco_parachoque_d_4.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(0.650, 0.275, 1.763), h = vec3(0.158, 0.146, 0.145), kg = 0.80 },
    parachoque_d_5 = { arq = 'p500_destroco_parachoque_d_5.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(-0.604, 0.276, 1.763), h = vec3(0.203, 0.148, 0.145), kg = 0.80 },
    parachoque_d_6 = { arq = 'p500_destroco_parachoque_d_6.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(0.386, 0.228, 1.764), h = vec3(0.194, 0.100, 0.145), kg = 0.80 },
    parachoque_d_7 = { arq = 'p500_destroco_parachoque_d_7.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(0.651, 0.504, 1.763), h = vec3(0.157, 0.170, 0.145), kg = 0.80 },
    parachoque_d_8 = { arq = 'p500_destroco_parachoque_d_8.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(-0.418, 0.448, 1.843), h = vec3(0.205, 0.223, 0.065), kg = 0.80 },
    parachoque_d_9 = { arq = 'p500_destroco_parachoque_d_9.kn5', piv = vec3(0.0000, 0.4024, 1.9054), c = vec3(0.274, 0.475, 1.842), h = vec3(0.274, 0.188, 0.066), kg = 0.80 },
    parachoque_t_0 = { arq = 'p500_destroco_parachoque_t_0.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(0.599, 0.545, -1.819), h = vec3(0.211, 0.149, 0.097), kg = 0.80 },
    parachoque_t_1 = { arq = 'p500_destroco_parachoque_t_1.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(-0.166, 0.496, -1.840), h = vec3(0.209, 0.164, 0.078), kg = 0.80 },
    parachoque_t_2 = { arq = 'p500_destroco_parachoque_t_2.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(-0.667, 0.539, -1.817), h = vec3(0.141, 0.155, 0.095), kg = 0.80 },
    parachoque_t_3 = { arq = 'p500_destroco_parachoque_t_3.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(-0.340, 0.295, -1.819), h = vec3(0.193, 0.136, 0.097), kg = 0.80 },
    parachoque_t_4 = { arq = 'p500_destroco_parachoque_t_4.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(0.250, 0.503, -1.840), h = vec3(0.250, 0.181, 0.079), kg = 0.80 },
    parachoque_t_5 = { arq = 'p500_destroco_parachoque_t_5.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(-0.008, 0.315, -1.795), h = vec3(0.281, 0.157, 0.073), kg = 0.80 },
    parachoque_t_6 = { arq = 'p500_destroco_parachoque_t_6.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(0.351, 0.306, -1.819), h = vec3(0.182, 0.146, 0.097), kg = 0.80 },
    parachoque_t_7 = { arq = 'p500_destroco_parachoque_t_7.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(0.625, 0.369, -1.818), h = vec3(0.185, 0.208, 0.096), kg = 0.80 },
    parachoque_t_8 = { arq = 'p500_destroco_parachoque_t_8.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(-0.630, 0.318, -1.817), h = vec3(0.178, 0.158, 0.096), kg = 0.80 },
    parachoque_t_9 = { arq = 'p500_destroco_parachoque_t_9.kn5', piv = vec3(0.0000, 0.4277, -1.9150), c = vec3(-0.425, 0.527, -1.872), h = vec3(0.175, 0.157, 0.046), kg = 0.80 },
    splitter_0 = { arq = 'p500_destroco_splitter_0.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(-0.112, 0.078, 1.816), h = vec3(0.238, 0.010, 0.169), kg = 0.60 },
    splitter_1 = { arq = 'p500_destroco_splitter_1.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(-0.675, 0.078, 1.651), h = vec3(0.225, 0.010, 0.126), kg = 0.60 },
    splitter_2 = { arq = 'p500_destroco_splitter_2.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(0.760, 0.266, 1.750), h = vec3(0.140, 0.194, 0.225), kg = 0.60 },
    splitter_3 = { arq = 'p500_destroco_splitter_3.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(-0.439, 0.078, 1.831), h = vec3(0.269, 0.010, 0.154), kg = 0.60 },
    splitter_4 = { arq = 'p500_destroco_splitter_4.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(0.196, 0.078, 1.877), h = vec3(0.316, 0.010, 0.108), kg = 0.60 },
    splitter_5 = { arq = 'p500_destroco_splitter_5.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(-0.787, 0.266, 1.712), h = vec3(0.113, 0.194, 0.187), kg = 0.60 },
    splitter_6 = { arq = 'p500_destroco_splitter_6.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(0.113, 0.078, 1.661), h = vec3(0.338, 0.010, 0.136), kg = 0.60 },
    splitter_7 = { arq = 'p500_destroco_splitter_7.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(0.593, 0.078, 1.755), h = vec3(0.306, 0.010, 0.230), kg = 0.60 },
    splitter_8 = { arq = 'p500_destroco_splitter_8.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(-0.673, 0.078, 1.753), h = vec3(0.227, 0.010, 0.228), kg = 0.60 },
    splitter_9 = { arq = 'p500_destroco_splitter_9.kn5', piv = vec3(0.0000, 0.0850, 1.5400), c = vec3(-0.225, 0.078, 1.661), h = vec3(0.226, 0.010, 0.136), kg = 0.60 },
    difusor_0 = { arq = 'p500_destroco_difusor_0.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(-0.580, 0.249, -1.860), h = vec3(0.070, 0.149, 0.095), kg = 0.60 },
    difusor_1 = { arq = 'p500_destroco_difusor_1.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(0.580, 0.249, -1.888), h = vec3(0.070, 0.149, 0.068), kg = 0.60 },
    difusor_2 = { arq = 'p500_destroco_difusor_2.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(-0.500, 0.167, -1.665), h = vec3(0.150, 0.067, 0.210), kg = 0.60 },
    difusor_3 = { arq = 'p500_destroco_difusor_3.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(-0.210, 0.377, -1.855), h = vec3(0.160, 0.129, 0.100), kg = 0.60 },
    difusor_4 = { arq = 'p500_destroco_difusor_4.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(0.185, 0.377, -1.855), h = vec3(0.185, 0.129, 0.100), kg = 0.60 },
    difusor_5 = { arq = 'p500_destroco_difusor_5.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(0.508, 0.195, -1.800), h = vec3(0.142, 0.095, 0.155), kg = 0.60 },
    difusor_6 = { arq = 'p500_destroco_difusor_6.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(0.000, 0.377, -1.839), h = vec3(0.175, 0.129, 0.084), kg = 0.60 },
    difusor_7 = { arq = 'p500_destroco_difusor_7.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(0.440, 0.140, -1.612), h = vec3(0.090, 0.040, 0.157), kg = 0.60 },
    difusor_8 = { arq = 'p500_destroco_difusor_8.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(-0.273, 0.249, -1.821), h = vec3(0.098, 0.149, 0.134), kg = 0.60 },
    difusor_9 = { arq = 'p500_destroco_difusor_9.kn5', piv = vec3(0.0000, 0.2600, -1.7550), c = vec3(0.263, 0.249, -1.855), h = vec3(0.108, 0.149, 0.100), kg = 0.60 },
    carenagem_de_0 = { arq = 'p500_destroco_carenagem_de_0.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.604, 0.370, 0.776), h = vec3(0.174, 0.163, 0.033), kg = 0.40 },
    carenagem_de_1 = { arq = 'p500_destroco_carenagem_de_1.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.604, 0.309, 1.451), h = vec3(0.174, 0.114, 0.015), kg = 0.40 },
    carenagem_de_2 = { arq = 'p500_destroco_carenagem_de_2.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.794, 0.573, 0.869), h = vec3(0.131, 0.143, 0.126), kg = 0.40 },
    carenagem_de_3 = { arq = 'p500_destroco_carenagem_de_3.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.794, 0.593, 1.385), h = vec3(0.131, 0.123, 0.147), kg = 0.40 },
    carenagem_de_4 = { arq = 'p500_destroco_carenagem_de_4.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.604, 0.581, 0.923), h = vec3(0.174, 0.100, 0.146), kg = 0.40 },
    carenagem_de_5 = { arq = 'p500_destroco_carenagem_de_5.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.634, 0.519, 1.423), h = vec3(0.204, 0.121, 0.118), kg = 0.40 },
    carenagem_de_6 = { arq = 'p500_destroco_carenagem_de_6.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.794, 0.326, 0.752), h = vec3(0.131, 0.140, 0.017), kg = 0.40 },
    carenagem_de_7 = { arq = 'p500_destroco_carenagem_de_7.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.794, 0.683, 1.113), h = vec3(0.131, 0.035, 0.162), kg = 0.40 },
    carenagem_de_8 = { arq = 'p500_destroco_carenagem_de_8.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.794, 0.371, 1.491), h = vec3(0.131, 0.201, 0.067), kg = 0.40 },
    carenagem_de_9 = { arq = 'p500_destroco_carenagem_de_9.kn5', piv = vec3(0.9250, 0.7188, 1.1465), c = vec3(0.604, 0.640, 1.186), h = vec3(0.174, 0.042, 0.159), kg = 0.40 },
    carenagem_te_0 = { arq = 'p500_destroco_carenagem_te_0.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.794, 0.330, -1.649), h = vec3(0.131, 0.137, 0.044), kg = 0.50 },
    carenagem_te_1 = { arq = 'p500_destroco_carenagem_te_1.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.794, 0.611, -0.894), h = vec3(0.131, 0.135, 0.114), kg = 0.50 },
    carenagem_te_2 = { arq = 'p500_destroco_carenagem_te_2.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.736, 0.680, -1.123), h = vec3(0.189, 0.079, 0.168), kg = 0.50 },
    carenagem_te_3 = { arq = 'p500_destroco_carenagem_te_3.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.794, 0.681, -1.384), h = vec3(0.131, 0.078, 0.159), kg = 0.50 },
    carenagem_te_4 = { arq = 'p500_destroco_carenagem_te_4.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.546, 0.394, -0.916), h = vec3(0.116, 0.188, 0.042), kg = 0.50 },
    carenagem_te_5 = { arq = 'p500_destroco_carenagem_te_5.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.546, 0.629, -1.067), h = vec3(0.116, 0.082, 0.135), kg = 0.50 },
    carenagem_te_6 = { arq = 'p500_destroco_carenagem_te_6.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.794, 0.588, -1.585), h = vec3(0.131, 0.156, 0.105), kg = 0.50 },
    carenagem_te_7 = { arq = 'p500_destroco_carenagem_te_7.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.623, 0.387, -1.629), h = vec3(0.193, 0.169, 0.063), kg = 0.50 },
    carenagem_te_8 = { arq = 'p500_destroco_carenagem_te_8.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.794, 0.352, -0.842), h = vec3(0.131, 0.176, 0.069), kg = 0.50 },
    carenagem_te_9 = { arq = 'p500_destroco_carenagem_te_9.kn5', piv = vec3(0.9250, 0.7589, -1.2330), c = vec3(0.604, 0.623, -1.378), h = vec3(0.174, 0.091, 0.205), kg = 0.50 },
    carenagem_dd_0 = { arq = 'p500_destroco_carenagem_dd_0.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.546, 0.359, 1.437), h = vec3(0.116, 0.163, 0.029), kg = 0.40 },
    carenagem_dd_1 = { arq = 'p500_destroco_carenagem_dd_1.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.794, 0.655, 0.964), h = vec3(0.131, 0.064, 0.148), kg = 0.40 },
    carenagem_dd_2 = { arq = 'p500_destroco_carenagem_dd_2.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.736, 0.334, 1.496), h = vec3(0.189, 0.164, 0.062), kg = 0.40 },
    carenagem_dd_3 = { arq = 'p500_destroco_carenagem_dd_3.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.604, 0.383, 0.786), h = vec3(0.174, 0.176, 0.042), kg = 0.40 },
    carenagem_dd_4 = { arq = 'p500_destroco_carenagem_dd_4.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.736, 0.635, 1.259), h = vec3(0.189, 0.084, 0.193), kg = 0.40 },
    carenagem_dd_5 = { arq = 'p500_destroco_carenagem_dd_5.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.794, 0.317, 0.752), h = vec3(0.131, 0.131, 0.017), kg = 0.40 },
    carenagem_dd_6 = { arq = 'p500_destroco_carenagem_dd_6.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.546, 0.606, 0.968), h = vec3(0.116, 0.076, 0.162), kg = 0.40 },
    carenagem_dd_7 = { arq = 'p500_destroco_carenagem_dd_7.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.794, 0.563, 0.812), h = vec3(0.131, 0.142, 0.073), kg = 0.40 },
    carenagem_dd_8 = { arq = 'p500_destroco_carenagem_dd_8.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.794, 0.565, 1.445), h = vec3(0.131, 0.121, 0.106), kg = 0.40 },
    carenagem_dd_9 = { arq = 'p500_destroco_carenagem_dd_9.kn5', piv = vec3(-0.9250, 0.7188, 1.1465), c = vec3(-0.546, 0.593, 1.276), h = vec3(0.116, 0.089, 0.146), kg = 0.40 },
    carenagem_td_0 = { arq = 'p500_destroco_carenagem_td_0.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.604, 0.675, -1.200), h = vec3(0.174, 0.038, 0.183), kg = 0.50 },
    carenagem_td_1 = { arq = 'p500_destroco_carenagem_td_1.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.794, 0.595, -0.937), h = vec3(0.131, 0.157, 0.157), kg = 0.50 },
    carenagem_td_2 = { arq = 'p500_destroco_carenagem_td_2.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.852, 0.356, -1.647), h = vec3(0.073, 0.163, 0.046), kg = 0.50 },
    carenagem_td_3 = { arq = 'p500_destroco_carenagem_td_3.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.794, 0.352, -0.839), h = vec3(0.131, 0.176, 0.066), kg = 0.50 },
    carenagem_td_4 = { arq = 'p500_destroco_carenagem_td_4.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.546, 0.613, -1.482), h = vec3(0.116, 0.080, 0.101), kg = 0.50 },
    carenagem_td_5 = { arq = 'p500_destroco_carenagem_td_5.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.794, 0.714, -1.189), h = vec3(0.131, 0.045, 0.156), kg = 0.50 },
    carenagem_td_6 = { arq = 'p500_destroco_carenagem_td_6.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.604, 0.610, -1.017), h = vec3(0.174, 0.080, 0.096), kg = 0.50 },
    carenagem_td_7 = { arq = 'p500_destroco_carenagem_td_7.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.604, 0.377, -0.905), h = vec3(0.174, 0.171, 0.030), kg = 0.50 },
    carenagem_td_8 = { arq = 'p500_destroco_carenagem_td_8.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.794, 0.614, -1.487), h = vec3(0.131, 0.144, 0.200), kg = 0.50 },
    carenagem_td_9 = { arq = 'p500_destroco_carenagem_td_9.kn5', piv = vec3(-0.9250, 0.7589, -1.2330), c = vec3(-0.604, 0.397, -1.592), h = vec3(0.174, 0.179, 0.040), kg = 0.50 },
    saia_e_0 = { arq = 'p500_destroco_saia_e_0.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.852, 0.155, 0.021), h = vec3(0.061, 0.080, 0.184), kg = 0.30 },
    saia_e_1 = { arq = 'p500_destroco_saia_e_1.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.852, 0.155, -0.438), h = vec3(0.061, 0.080, 0.092), kg = 0.30 },
    saia_e_2 = { arq = 'p500_destroco_saia_e_2.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.852, 0.155, -0.071), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_e_3 = { arq = 'p500_destroco_saia_e_3.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.812, 0.095, 0.296), h = vec3(0.022, 0.020, 0.092), kg = 0.30 },
    saia_e_4 = { arq = 'p500_destroco_saia_e_4.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.852, 0.155, 0.204), h = vec3(0.061, 0.080, 0.185), kg = 0.30 },
    saia_e_5 = { arq = 'p500_destroco_saia_e_5.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.852, 0.155, 0.662), h = vec3(0.061, 0.080, 0.094), kg = 0.30 },
    saia_e_6 = { arq = 'p500_destroco_saia_e_6.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.851, 0.155, -0.762), h = vec3(0.061, 0.080, 0.051), kg = 0.30 },
    saia_e_7 = { arq = 'p500_destroco_saia_e_7.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.852, 0.155, -0.255), h = vec3(0.061, 0.080, 0.092), kg = 0.30 },
    saia_e_8 = { arq = 'p500_destroco_saia_e_8.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.852, 0.155, 0.478), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_e_9 = { arq = 'p500_destroco_saia_e_9.kn5', piv = vec3(0.9120, 0.2350, -0.0290), c = vec3(0.852, 0.155, -0.621), h = vec3(0.061, 0.080, 0.092), kg = 0.30 },
    saia_d_0 = { arq = 'p500_destroco_saia_d_0.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, -0.507), h = vec3(0.061, 0.080, 0.069), kg = 0.30 },
    saia_d_1 = { arq = 'p500_destroco_saia_d_1.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, 0.707), h = vec3(0.061, 0.080, 0.048), kg = 0.30 },
    saia_d_2 = { arq = 'p500_destroco_saia_d_2.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, 0.113), h = vec3(0.061, 0.080, 0.092), kg = 0.30 },
    saia_d_3 = { arq = 'p500_destroco_saia_d_3.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, 0.387), h = vec3(0.061, 0.080, 0.047), kg = 0.30 },
    saia_d_4 = { arq = 'p500_destroco_saia_d_4.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, -0.392), h = vec3(0.061, 0.080, 0.092), kg = 0.30 },
    saia_d_5 = { arq = 'p500_destroco_saia_d_5.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, 0.249), h = vec3(0.061, 0.080, 0.093), kg = 0.30 },
    saia_d_6 = { arq = 'p500_destroco_saia_d_6.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, 0.547), h = vec3(0.061, 0.080, 0.116), kg = 0.30 },
    saia_d_7 = { arq = 'p500_destroco_saia_d_7.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, -0.671), h = vec3(0.061, 0.080, 0.142), kg = 0.30 },
    saia_d_8 = { arq = 'p500_destroco_saia_d_8.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, -0.232), h = vec3(0.061, 0.080, 0.070), kg = 0.30 },
    saia_d_9 = { arq = 'p500_destroco_saia_d_9.kn5', piv = vec3(-0.9120, 0.2350, -0.0290), c = vec3(-0.852, 0.155, -0.048), h = vec3(0.061, 0.080, 0.116), kg = 0.30 },
    capo_0 = { arq = 'p500_destroco_capo_0.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(-0.376, 0.857, 1.655), h = vec3(0.306, 0.024, 0.210), kg = 1.00 },
    capo_1 = { arq = 'p500_destroco_capo_1.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(0.535, 0.893, 1.027), h = vec3(0.155, 0.016, 0.174), kg = 1.00 },
    capo_2 = { arq = 'p500_destroco_capo_2.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(0.000, 0.881, 1.353), h = vec3(0.281, 0.023, 0.297), kg = 1.00 },
    capo_3 = { arq = 'p500_destroco_capo_3.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(-0.484, 0.874, 1.378), h = vec3(0.204, 0.019, 0.178), kg = 1.00 },
    capo_4 = { arq = 'p500_destroco_capo_4.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(0.201, 0.896, 1.060), h = vec3(0.270, 0.014, 0.205), kg = 1.00 },
    capo_5 = { arq = 'p500_destroco_capo_5.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(-0.190, 0.897, 1.036), h = vec3(0.190, 0.014, 0.178), kg = 1.00 },
    capo_6 = { arq = 'p500_destroco_capo_6.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(0.429, 0.872, 1.399), h = vec3(0.258, 0.024, 0.250), kg = 1.00 },
    capo_7 = { arq = 'p500_destroco_capo_7.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(-0.484, 0.891, 1.091), h = vec3(0.204, 0.018, 0.234), kg = 1.00 },
    capo_8 = { arq = 'p500_destroco_capo_8.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(0.055, 0.853, 1.732), h = vec3(0.227, 0.020, 0.134), kg = 1.00 },
    capo_9 = { arq = 'p500_destroco_capo_9.kn5', piv = vec3(0.0000, 0.8994, 0.8550), c = vec3(0.426, 0.853, 1.706), h = vec3(0.255, 0.020, 0.162), kg = 1.00 },
    espelho_e_0 = { arq = 'p500_destroco_espelho_e_0.kn5', piv = vec3(0.7611, 0.9301, 0.6223), c = vec3(0.840, 0.957, 0.532), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_e_1 = { arq = 'p500_destroco_espelho_e_1.kn5', piv = vec3(0.7611, 0.9301, 0.6223), c = vec3(0.769, 0.920, 0.585), h = vec3(0.042, 0.029, 0.055), kg = 0.40 },
    espelho_e_2 = { arq = 'p500_destroco_espelho_e_2.kn5', piv = vec3(0.7611, 0.9301, 0.6223), c = vec3(0.840, 0.957, 0.494), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    espelho_d_0 = { arq = 'p500_destroco_espelho_d_0.kn5', piv = vec3(-0.7612, 0.9301, 0.6223), c = vec3(-0.840, 0.957, 0.532), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_d_1 = { arq = 'p500_destroco_espelho_d_1.kn5', piv = vec3(-0.7612, 0.9301, 0.6223), c = vec3(-0.769, 0.920, 0.585), h = vec3(0.042, 0.029, 0.055), kg = 0.40 },
    espelho_d_2 = { arq = 'p500_destroco_espelho_d_2.kn5', piv = vec3(-0.7612, 0.9301, 0.6223), c = vec3(-0.840, 0.957, 0.494), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    asa_0 = { arq = 'p500_destroco_asa_0.kn5', piv = vec3(0.0000, 1.1971, -1.8425), c = vec3(-0.075, 1.216, -1.942), h = vec3(0.225, 0.047, 0.099), kg = 0.70 },
    asa_1 = { arq = 'p500_destroco_asa_1.kn5', piv = vec3(0.0000, 1.1971, -1.8425), c = vec3(0.413, 1.184, -1.769), h = vec3(0.188, 0.026, 0.124), kg = 0.70 },
    asa_2 = { arq = 'p500_destroco_asa_2.kn5', piv = vec3(0.0000, 1.1971, -1.8425), c = vec3(-0.413, 1.184, -1.769), h = vec3(0.188, 0.026, 0.124), kg = 0.70 },
    asa_3 = { arq = 'p500_destroco_asa_3.kn5', piv = vec3(0.0000, 1.1971, -1.8425), c = vec3(-0.375, 1.216, -1.942), h = vec3(0.225, 0.047, 0.099), kg = 0.70 },
    asa_4 = { arq = 'p500_destroco_asa_4.kn5', piv = vec3(0.0000, 1.1971, -1.8425), c = vec3(0.113, 1.193, -1.822), h = vec3(0.188, 0.035, 0.177), kg = 0.70 },
    asa_5 = { arq = 'p500_destroco_asa_5.kn5', piv = vec3(0.0000, 1.1971, -1.8425), c = vec3(-0.150, 1.184, -1.766), h = vec3(0.150, 0.026, 0.121), kg = 0.70 },
    asa_6 = { arq = 'p500_destroco_asa_6.kn5', piv = vec3(0.0000, 1.1971, -1.8425), c = vec3(0.225, 1.216, -1.942), h = vec3(0.225, 0.047, 0.099), kg = 0.70 },
    asa_7 = { arq = 'p500_destroco_asa_7.kn5', piv = vec3(0.0000, 1.1971, -1.8425), c = vec3(0.450, 1.211, -1.880), h = vec3(0.150, 0.053, 0.161), kg = 0.70 },
    asa_8 = { arq = 'p500_destroco_asa_8.kn5', piv = vec3(0.0000, 1.2029, -1.4356), c = vec3(0.605, 1.177, -1.850), h = vec3(0.010, 0.094, 0.285), kg = 0.70 },
    asa_9 = { arq = 'p500_destroco_asa_9.kn5', piv = vec3(0.0000, 1.2029, -1.4356), c = vec3(-0.605, 1.177, -1.850), h = vec3(0.010, 0.094, 0.285), kg = 0.70 },
  },
  cj_trilha_500_v0939_detritos10 = {
    parachoque_d_0 = { arq = 'p500_destroco_parachoque_d_0.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(-0.073, 0.255, 1.656), h = vec3(0.247, 0.127, 0.146), kg = 0.80 },
    parachoque_d_1 = { arq = 'p500_destroco_parachoque_d_1.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(0.369, 0.474, 1.717), h = vec3(0.174, 0.182, 0.081), kg = 0.80 },
    parachoque_d_2 = { arq = 'p500_destroco_parachoque_d_2.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(0.575, 0.290, 1.643), h = vec3(0.231, 0.163, 0.133), kg = 0.80 },
    parachoque_d_3 = { arq = 'p500_destroco_parachoque_d_3.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(-0.660, 0.259, 1.631), h = vec3(0.146, 0.131, 0.121), kg = 0.80 },
    parachoque_d_4 = { arq = 'p500_destroco_parachoque_d_4.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(0.065, 0.410, 1.719), h = vec3(0.197, 0.214, 0.083), kg = 0.80 },
    parachoque_d_5 = { arq = 'p500_destroco_parachoque_d_5.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(-0.674, 0.500, 1.623), h = vec3(0.132, 0.168, 0.114), kg = 0.80 },
    parachoque_d_6 = { arq = 'p500_destroco_parachoque_d_6.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(-0.393, 0.230, 1.638), h = vec3(0.205, 0.101, 0.128), kg = 0.80 },
    parachoque_d_7 = { arq = 'p500_destroco_parachoque_d_7.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(0.267, 0.234, 1.654), h = vec3(0.215, 0.106, 0.144), kg = 0.80 },
    parachoque_d_8 = { arq = 'p500_destroco_parachoque_d_8.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(0.641, 0.500, 1.633), h = vec3(0.165, 0.168, 0.123), kg = 0.80 },
    parachoque_d_9 = { arq = 'p500_destroco_parachoque_d_9.kn5', piv = vec3(0.0000, 0.3993, 1.7989), c = vec3(-0.348, 0.453, 1.718), h = vec3(0.251, 0.202, 0.083), kg = 0.80 },
    parachoque_t_0 = { arq = 'p500_destroco_parachoque_t_0.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(0.588, 0.547, -1.728), h = vec3(0.222, 0.148, 0.097), kg = 0.80 },
    parachoque_t_1 = { arq = 'p500_destroco_parachoque_t_1.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(-0.682, 0.369, -1.724), h = vec3(0.128, 0.203, 0.094), kg = 0.80 },
    parachoque_t_2 = { arq = 'p500_destroco_parachoque_t_2.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(0.249, 0.539, -1.758), h = vec3(0.249, 0.145, 0.069), kg = 0.80 },
    parachoque_t_3 = { arq = 'p500_destroco_parachoque_t_3.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(-0.620, 0.557, -1.727), h = vec3(0.190, 0.138, 0.096), kg = 0.80 },
    parachoque_t_4 = { arq = 'p500_destroco_parachoque_t_4.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(-0.440, 0.422, -1.728), h = vec3(0.236, 0.259, 0.098), kg = 0.80 },
    parachoque_t_5 = { arq = 'p500_destroco_parachoque_t_5.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(0.154, 0.349, -1.729), h = vec3(0.225, 0.187, 0.098), kg = 0.80 },
    parachoque_t_6 = { arq = 'p500_destroco_parachoque_t_6.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(-0.145, 0.290, -1.706), h = vec3(0.145, 0.128, 0.075), kg = 0.80 },
    parachoque_t_7 = { arq = 'p500_destroco_parachoque_t_7.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(0.653, 0.367, -1.726), h = vec3(0.157, 0.202, 0.095), kg = 0.80 },
    parachoque_t_8 = { arq = 'p500_destroco_parachoque_t_8.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(-0.220, 0.518, -1.746), h = vec3(0.273, 0.166, 0.080), kg = 0.80 },
    parachoque_t_9 = { arq = 'p500_destroco_parachoque_t_9.kn5', piv = vec3(0.0000, 0.4297, -1.8230), c = vec3(0.442, 0.321, -1.728), h = vec3(0.158, 0.159, 0.096), kg = 0.80 },
    splitter_0 = { arq = 'p500_destroco_splitter_0.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(-0.189, 0.078, 1.770), h = vec3(0.261, 0.010, 0.078), kg = 0.60 },
    splitter_1 = { arq = 'p500_destroco_splitter_1.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(-0.666, 0.078, 1.582), h = vec3(0.234, 0.010, 0.163), kg = 0.60 },
    splitter_2 = { arq = 'p500_destroco_splitter_2.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(-0.413, 0.078, 1.618), h = vec3(0.276, 0.010, 0.199), kg = 0.60 },
    splitter_3 = { arq = 'p500_destroco_splitter_3.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(0.416, 0.078, 1.623), h = vec3(0.273, 0.010, 0.204), kg = 0.60 },
    splitter_4 = { arq = 'p500_destroco_splitter_4.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(-0.787, 0.273, 1.568), h = vec3(0.089, 0.188, 0.096), kg = 0.60 },
    splitter_5 = { arq = 'p500_destroco_splitter_5.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(0.787, 0.273, 1.568), h = vec3(0.089, 0.188, 0.096), kg = 0.60 },
    splitter_6 = { arq = 'p500_destroco_splitter_6.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(0.675, 0.078, 1.571), h = vec3(0.225, 0.010, 0.152), kg = 0.60 },
    splitter_7 = { arq = 'p500_destroco_splitter_7.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(0.173, 0.078, 1.735), h = vec3(0.244, 0.010, 0.114), kg = 0.60 },
    splitter_8 = { arq = 'p500_destroco_splitter_8.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(-0.111, 0.078, 1.625), h = vec3(0.343, 0.010, 0.206), kg = 0.60 },
    splitter_9 = { arq = 'p500_destroco_splitter_9.kn5', piv = vec3(0.0000, 0.0850, 1.4330), c = vec3(0.193, 0.078, 1.544), h = vec3(0.258, 0.010, 0.125), kg = 0.60 },
    difusor_0 = { arq = 'p500_destroco_difusor_0.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(-0.585, 0.195, -1.694), h = vec3(0.065, 0.095, 0.155), kg = 0.60 },
    difusor_1 = { arq = 'p500_destroco_difusor_1.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(0.580, 0.249, -1.754), h = vec3(0.070, 0.149, 0.095), kg = 0.60 },
    difusor_2 = { arq = 'p500_destroco_difusor_2.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(-0.352, 0.296, -1.715), h = vec3(0.177, 0.196, 0.134), kg = 0.60 },
    difusor_3 = { arq = 'p500_destroco_difusor_3.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(0.073, 0.377, -1.740), h = vec3(0.160, 0.129, 0.091), kg = 0.60 },
    difusor_4 = { arq = 'p500_destroco_difusor_4.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(0.229, 0.303, -1.749), h = vec3(0.141, 0.203, 0.100), kg = 0.60 },
    difusor_5 = { arq = 'p500_destroco_difusor_5.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(0.580, 0.167, -1.559), h = vec3(0.070, 0.067, 0.210), kg = 0.60 },
    difusor_6 = { arq = 'p500_destroco_difusor_6.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(-0.168, 0.377, -1.740), h = vec3(0.168, 0.129, 0.091), kg = 0.60 },
    difusor_7 = { arq = 'p500_destroco_difusor_7.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(-0.440, 0.140, -1.504), h = vec3(0.090, 0.040, 0.155), kg = 0.60 },
    difusor_8 = { arq = 'p500_destroco_difusor_8.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(-0.580, 0.286, -1.782), h = vec3(0.070, 0.112, 0.067), kg = 0.60 },
    difusor_9 = { arq = 'p500_destroco_difusor_9.kn5', piv = vec3(0.0000, 0.2600, -1.6490), c = vec3(0.360, 0.147, -1.559), h = vec3(0.010, 0.047, 0.210), kg = 0.60 },
    carenagem_de_0 = { arq = 'p500_destroco_carenagem_de_0.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.604, 0.385, 0.771), h = vec3(0.174, 0.178, 0.044), kg = 0.40 },
    carenagem_de_1 = { arq = 'p500_destroco_carenagem_de_1.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.794, 0.680, 1.027), h = vec3(0.131, 0.074, 0.199), kg = 0.40 },
    carenagem_de_2 = { arq = 'p500_destroco_carenagem_de_2.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.794, 0.593, 0.795), h = vec3(0.131, 0.154, 0.086), kg = 0.40 },
    carenagem_de_3 = { arq = 'p500_destroco_carenagem_de_3.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.794, 0.689, 1.220), h = vec3(0.131, 0.065, 0.124), kg = 0.40 },
    carenagem_de_4 = { arq = 'p500_destroco_carenagem_de_4.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.736, 0.306, 1.501), h = vec3(0.189, 0.152, 0.081), kg = 0.40 },
    carenagem_de_5 = { arq = 'p500_destroco_carenagem_de_5.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.604, 0.603, 0.963), h = vec3(0.174, 0.080, 0.179), kg = 0.40 },
    carenagem_de_6 = { arq = 'p500_destroco_carenagem_de_6.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.604, 0.603, 1.256), h = vec3(0.174, 0.079, 0.137), kg = 0.40 },
    carenagem_de_7 = { arq = 'p500_destroco_carenagem_de_7.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.546, 0.381, 1.405), h = vec3(0.116, 0.186, 0.046), kg = 0.40 },
    carenagem_de_8 = { arq = 'p500_destroco_carenagem_de_8.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.794, 0.332, 0.737), h = vec3(0.131, 0.161, 0.028), kg = 0.40 },
    carenagem_de_9 = { arq = 'p500_destroco_carenagem_de_9.kn5', piv = vec3(0.9250, 0.7545, 1.1452), c = vec3(0.736, 0.572, 1.419), h = vec3(0.189, 0.173, 0.161), kg = 0.40 },
    carenagem_te_0 = { arq = 'p500_destroco_carenagem_te_0.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.794, 0.387, -1.602), h = vec3(0.131, 0.208, 0.054), kg = 0.50 },
    carenagem_te_1 = { arq = 'p500_destroco_carenagem_te_1.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.604, 0.595, -0.962), h = vec3(0.174, 0.083, 0.087), kg = 0.50 },
    carenagem_te_2 = { arq = 'p500_destroco_carenagem_te_2.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.794, 0.621, -0.862), h = vec3(0.131, 0.163, 0.161), kg = 0.50 },
    carenagem_te_3 = { arq = 'p500_destroco_carenagem_te_3.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.794, 0.344, -0.783), h = vec3(0.131, 0.184, 0.087), kg = 0.50 },
    carenagem_te_4 = { arq = 'p500_destroco_carenagem_te_4.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.604, 0.368, -1.573), h = vec3(0.174, 0.149, 0.022), kg = 0.50 },
    carenagem_te_5 = { arq = 'p500_destroco_carenagem_te_5.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.852, 0.640, -1.487), h = vec3(0.073, 0.151, 0.161), kg = 0.50 },
    carenagem_te_6 = { arq = 'p500_destroco_carenagem_te_6.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.604, 0.585, -1.462), h = vec3(0.174, 0.105, 0.109), kg = 0.50 },
    carenagem_te_7 = { arq = 'p500_destroco_carenagem_te_7.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.604, 0.688, -1.197), h = vec3(0.174, 0.026, 0.176), kg = 0.50 },
    carenagem_te_8 = { arq = 'p500_destroco_carenagem_te_8.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.794, 0.724, -1.145), h = vec3(0.131, 0.071, 0.219), kg = 0.50 },
    carenagem_te_9 = { arq = 'p500_destroco_carenagem_te_9.kn5', piv = vec3(0.9250, 0.7947, -1.1760), c = vec3(0.604, 0.373, -0.865), h = vec3(0.174, 0.167, 0.028), kg = 0.50 },
    carenagem_dd_0 = { arq = 'p500_destroco_carenagem_dd_0.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.546, 0.355, 1.424), h = vec3(0.116, 0.159, 0.027), kg = 0.40 },
    carenagem_dd_1 = { arq = 'p500_destroco_carenagem_dd_1.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.604, 0.354, 0.750), h = vec3(0.174, 0.147, 0.023), kg = 0.40 },
    carenagem_dd_2 = { arq = 'p500_destroco_carenagem_dd_2.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.736, 0.667, 1.170), h = vec3(0.189, 0.088, 0.265), kg = 0.40 },
    carenagem_dd_3 = { arq = 'p500_destroco_carenagem_dd_3.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.604, 0.578, 0.936), h = vec3(0.174, 0.105, 0.178), kg = 0.40 },
    carenagem_dd_4 = { arq = 'p500_destroco_carenagem_dd_4.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.736, 0.346, 1.496), h = vec3(0.189, 0.192, 0.086), kg = 0.40 },
    carenagem_dd_5 = { arq = 'p500_destroco_carenagem_dd_5.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.794, 0.314, 0.732), h = vec3(0.131, 0.143, 0.023), kg = 0.40 },
    carenagem_dd_6 = { arq = 'p500_destroco_carenagem_dd_6.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.794, 0.692, 0.936), h = vec3(0.131, 0.062, 0.103), kg = 0.40 },
    carenagem_dd_7 = { arq = 'p500_destroco_carenagem_dd_7.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.794, 0.584, 0.828), h = vec3(0.131, 0.163, 0.119), kg = 0.40 },
    carenagem_dd_8 = { arq = 'p500_destroco_carenagem_dd_8.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.794, 0.597, 1.439), h = vec3(0.131, 0.131, 0.135), kg = 0.40 },
    carenagem_dd_9 = { arq = 'p500_destroco_carenagem_dd_9.kn5', piv = vec3(-0.9250, 0.7545, 1.1452), c = vec3(-0.546, 0.587, 1.253), h = vec3(0.116, 0.096, 0.158), kg = 0.40 },
    carenagem_td_0 = { arq = 'p500_destroco_carenagem_td_0.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.604, 0.631, -1.385), h = vec3(0.174, 0.082, 0.151), kg = 0.50 },
    carenagem_td_1 = { arq = 'p500_destroco_carenagem_td_1.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.794, 0.576, -0.828), h = vec3(0.131, 0.166, 0.129), kg = 0.50 },
    carenagem_td_2 = { arq = 'p500_destroco_carenagem_td_2.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.794, 0.324, -0.782), h = vec3(0.131, 0.163, 0.086), kg = 0.50 },
    carenagem_td_3 = { arq = 'p500_destroco_carenagem_td_3.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.794, 0.624, -1.525), h = vec3(0.131, 0.154, 0.126), kg = 0.50 },
    carenagem_td_4 = { arq = 'p500_destroco_carenagem_td_4.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.604, 0.386, -0.873), h = vec3(0.174, 0.180, 0.036), kg = 0.50 },
    carenagem_td_5 = { arq = 'p500_destroco_carenagem_td_5.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.794, 0.722, -1.326), h = vec3(0.131, 0.073, 0.156), kg = 0.50 },
    carenagem_td_6 = { arq = 'p500_destroco_carenagem_td_6.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.546, 0.397, -1.555), h = vec3(0.116, 0.179, 0.040), kg = 0.50 },
    carenagem_td_7 = { arq = 'p500_destroco_carenagem_td_7.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.852, 0.694, -0.998), h = vec3(0.073, 0.100, 0.210), kg = 0.50 },
    carenagem_td_8 = { arq = 'p500_destroco_carenagem_td_8.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.794, 0.368, -1.608), h = vec3(0.131, 0.189, 0.048), kg = 0.50 },
    carenagem_td_9 = { arq = 'p500_destroco_carenagem_td_9.kn5', piv = vec3(-0.9250, 0.7947, -1.1760), c = vec3(-0.604, 0.622, -1.086), h = vec3(0.174, 0.092, 0.202), kg = 0.50 },
    saia_e_0 = { arq = 'p500_destroco_saia_e_0.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.155, 0.109), h = vec3(0.061, 0.080, 0.088), kg = 0.30 },
    saia_e_1 = { arq = 'p500_destroco_saia_e_1.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.155, -0.588), h = vec3(0.061, 0.080, 0.088), kg = 0.30 },
    saia_e_2 = { arq = 'p500_destroco_saia_e_2.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.155, 0.545), h = vec3(0.061, 0.080, 0.176), kg = 0.30 },
    saia_e_3 = { arq = 'p500_destroco_saia_e_3.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.155, -0.327), h = vec3(0.061, 0.080, 0.175), kg = 0.30 },
    saia_e_4 = { arq = 'p500_destroco_saia_e_4.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.155, -0.152), h = vec3(0.061, 0.080, 0.175), kg = 0.30 },
    saia_e_5 = { arq = 'p500_destroco_saia_e_5.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.851, 0.155, -0.725), h = vec3(0.061, 0.080, 0.051), kg = 0.30 },
    saia_e_6 = { arq = 'p500_destroco_saia_e_6.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.155, 0.632), h = vec3(0.061, 0.080, 0.089), kg = 0.30 },
    saia_e_7 = { arq = 'p500_destroco_saia_e_7.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.155, -0.065), h = vec3(0.061, 0.080, 0.088), kg = 0.30 },
    saia_e_8 = { arq = 'p500_destroco_saia_e_8.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.155, 0.371), h = vec3(0.061, 0.080, 0.176), kg = 0.30 },
    saia_e_9 = { arq = 'p500_destroco_saia_e_9.kn5', piv = vec3(0.9120, 0.2350, -0.0275), c = vec3(0.852, 0.116, 0.283), h = vec3(0.061, 0.042, 0.089), kg = 0.30 },
    saia_d_0 = { arq = 'p500_destroco_saia_d_0.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, -0.501), h = vec3(0.061, 0.080, 0.175), kg = 0.30 },
    saia_d_1 = { arq = 'p500_destroco_saia_d_1.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, 0.109), h = vec3(0.061, 0.080, 0.088), kg = 0.30 },
    saia_d_2 = { arq = 'p500_destroco_saia_d_2.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, -0.065), h = vec3(0.061, 0.080, 0.088), kg = 0.30 },
    saia_d_3 = { arq = 'p500_destroco_saia_d_3.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, 0.372), h = vec3(0.061, 0.080, 0.175), kg = 0.30 },
    saia_d_4 = { arq = 'p500_destroco_saia_d_4.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, -0.638), h = vec3(0.061, 0.080, 0.138), kg = 0.30 },
    saia_d_5 = { arq = 'p500_destroco_saia_d_5.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, 0.283), h = vec3(0.061, 0.080, 0.089), kg = 0.30 },
    saia_d_6 = { arq = 'p500_destroco_saia_d_6.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, 0.632), h = vec3(0.061, 0.080, 0.089), kg = 0.30 },
    saia_d_7 = { arq = 'p500_destroco_saia_d_7.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, -0.327), h = vec3(0.061, 0.080, 0.175), kg = 0.30 },
    saia_d_8 = { arq = 'p500_destroco_saia_d_8.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, -0.065), h = vec3(0.061, 0.080, 0.088), kg = 0.30 },
    saia_d_9 = { arq = 'p500_destroco_saia_d_9.kn5', piv = vec3(-0.9120, 0.2350, -0.0275), c = vec3(-0.852, 0.155, 0.458), h = vec3(0.061, 0.080, 0.089), kg = 0.30 },
    capo_0 = { arq = 'p500_destroco_capo_0.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(0.242, 0.753, 1.596), h = vec3(0.292, 0.057, 0.168), kg = 1.00 },
    capo_1 = { arq = 'p500_destroco_capo_1.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(-0.198, 0.881, 1.052), h = vec3(0.198, 0.028, 0.142), kg = 1.00 },
    capo_2 = { arq = 'p500_destroco_capo_2.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(-0.126, 0.842, 1.284), h = vec3(0.270, 0.057, 0.250), kg = 1.00 },
    capo_3 = { arq = 'p500_destroco_capo_3.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(0.131, 0.877, 1.083), h = vec3(0.190, 0.033, 0.170), kg = 1.00 },
    capo_4 = { arq = 'p500_destroco_capo_4.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(-0.461, 0.854, 1.148), h = vec3(0.225, 0.054, 0.238), kg = 1.00 },
    capo_5 = { arq = 'p500_destroco_capo_5.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(-0.158, 0.753, 1.611), h = vec3(0.193, 0.056, 0.153), kg = 1.00 },
    capo_6 = { arq = 'p500_destroco_capo_6.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(0.504, 0.792, 1.434), h = vec3(0.184, 0.069, 0.281), kg = 1.00 },
    capo_7 = { arq = 'p500_destroco_capo_7.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(-0.460, 0.769, 1.540), h = vec3(0.226, 0.063, 0.210), kg = 1.00 },
    capo_8 = { arq = 'p500_destroco_capo_8.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(0.198, 0.821, 1.387), h = vec3(0.198, 0.038, 0.147), kg = 1.00 },
    capo_9 = { arq = 'p500_destroco_capo_9.kn5', piv = vec3(0.0000, 0.8977, 0.9110), c = vec3(0.505, 0.873, 1.092), h = vec3(0.185, 0.034, 0.184), kg = 1.00 },
    espelho_e_0 = { arq = 'p500_destroco_espelho_e_0.kn5', piv = vec3(0.7784, 0.9302, 0.7235), c = vec3(0.840, 0.957, 0.638), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_e_1 = { arq = 'p500_destroco_espelho_e_1.kn5', piv = vec3(0.7784, 0.9302, 0.7235), c = vec3(0.780, 0.920, 0.690), h = vec3(0.032, 0.029, 0.051), kg = 0.40 },
    espelho_e_2 = { arq = 'p500_destroco_espelho_e_2.kn5', piv = vec3(0.7784, 0.9302, 0.7235), c = vec3(0.840, 0.957, 0.600), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    espelho_d_0 = { arq = 'p500_destroco_espelho_d_0.kn5', piv = vec3(-0.7785, 0.9302, 0.7235), c = vec3(-0.840, 0.957, 0.638), h = vec3(0.080, 0.040, 0.044), kg = 0.40 },
    espelho_d_1 = { arq = 'p500_destroco_espelho_d_1.kn5', piv = vec3(-0.7785, 0.9302, 0.7235), c = vec3(-0.780, 0.920, 0.690), h = vec3(0.032, 0.029, 0.051), kg = 0.40 },
    espelho_d_2 = { arq = 'p500_destroco_espelho_d_2.kn5', piv = vec3(-0.7785, 0.9302, 0.7235), c = vec3(-0.840, 0.957, 0.600), h = vec3(0.070, 0.034, 0.010), kg = 0.40 },
    asa_0 = { arq = 'p500_destroco_asa_0.kn5', piv = vec3(0.0000, 1.2814, -1.6373), c = vec3(-0.062, 1.299, -1.707), h = vec3(0.188, 0.037, 0.069), kg = 0.70 },
    asa_1 = { arq = 'p500_destroco_asa_1.kn5', piv = vec3(0.0000, 1.2814, -1.6373), c = vec3(0.406, 1.295, -1.644), h = vec3(0.094, 0.041, 0.132), kg = 0.70 },
    asa_2 = { arq = 'p500_destroco_asa_2.kn5', piv = vec3(0.0000, 1.2814, -1.6373), c = vec3(-0.375, 1.295, -1.638), h = vec3(0.125, 0.041, 0.139), kg = 0.70 },
    asa_3 = { arq = 'p500_destroco_asa_3.kn5', piv = vec3(0.0000, 1.2814, -1.6373), c = vec3(0.062, 1.283, -1.638), h = vec3(0.125, 0.029, 0.139), kg = 0.70 },
    asa_4 = { arq = 'p500_destroco_asa_4.kn5', piv = vec3(0.0000, 1.2814, -1.6373), c = vec3(0.344, 1.274, -1.599), h = vec3(0.156, 0.020, 0.100), kg = 0.70 },
    asa_5 = { arq = 'p500_destroco_asa_5.kn5', piv = vec3(0.0000, 1.2814, -1.6373), c = vec3(0.250, 1.299, -1.709), h = vec3(0.125, 0.037, 0.068), kg = 0.70 },
    asa_6 = { arq = 'p500_destroco_asa_6.kn5', piv = vec3(0.0000, 1.2814, -1.6373), c = vec3(-0.156, 1.272, -1.584), h = vec3(0.094, 0.018, 0.085), kg = 0.70 },
    asa_7 = { arq = 'p500_destroco_asa_7.kn5', piv = vec3(0.0000, 1.2814, -1.6373), c = vec3(-0.312, 1.295, -1.652), h = vec3(0.188, 0.041, 0.124), kg = 0.70 },
    asa_8 = { arq = 'p500_destroco_asa_8.kn5', piv = vec3(0.0000, 1.3092, -1.3237), c = vec3(0.505, 1.261, -1.669), h = vec3(0.010, 0.089, 0.250), kg = 0.70 },
    asa_9 = { arq = 'p500_destroco_asa_9.kn5', piv = vec3(0.0000, 1.3092, -1.3237), c = vec3(-0.505, 1.261, -1.669), h = vec3(0.010, 0.089, 0.250), kg = 0.70 },
  },
}
local IDS = {}
for id in pairs(PECAS) do IDS[#IDS + 1] = id end
table.sort(IDS)

local carsRoot = ac.findNodes('carsRoot:yes')
local cena = ac.findNodes('dynamicRoot:yes')
local marca = nil                 -- nó CJ_DETRITOS_SERVIDOR (aviso para o script do carro)
local vistos = {}                 -- nome do nó -> { pos, parado, feito }
local solidas = {}                -- peças sólidas na pista, em ordem de chegada
local fisicaOk = nil              -- nil = ainda não testado
local sessao = -1
local procura = 0
local semArquivo = {}          -- caminhos de kn5 que o CSP não carregou

log('carregado; physics.allowed =', physics ~= nil and physics.allowed ~= nil and tostring(physics.allowed()) or 'sem physics')

local function criarMarca()
  if marca ~= nil or carsRoot == nil or carsRoot:size() == 0 then return end
  -- carsRoot só aceita nós de esfera (um nó comum ali derrubou o jogo no teste de 23/11)
  if carsRoot.createBoundingSphereNode == nil then marca = false return end
  local ok, n = pcall(carsRoot.createBoundingSphereNode, carsRoot, 'CJ_DETRITOS_SERVIDOR', 0.01)
  if ok and n ~= nil then marca = n else marca = false end
end

local function limparTudo(porque)
  for _, s in ipairs(solidas) do
    if s.body then pcall(s.body.dispose, s.body) end
    if s.model then pcall(s.model.dispose, s.model) end
    for _, m in ipairs(s.extras or {}) do pcall(m.dispose, m) end
  end
  if #solidas > 0 then log('pista limpa (' .. porque .. '):', #solidas, 'pecas') end
  solidas, vistos = {}, {}
end

local function descartarMaisVelha()
  local s = table.remove(solidas, 1)
  if s == nil then return end
  if s.body then pcall(s.body.dispose, s.body) end
  if s.model then pcall(s.model.dispose, s.model) end
  for _, m in ipairs(s.extras or {}) do pcall(m.dispose, m) end
end

-- troca o nó do carro (peça parada no chão) por cópia + corpo físico
local function solidificar(no, carIndex, id, P)
  if fisicaOk == false then return false end
  local W = no:getWorldTransformationRaw():clone()
  local pasta = ac.getFolder(ac.FolderID.ContentCars) .. '/' .. (ac.getCarID(carIndex) or '') .. '/extension/'
  local partes = P.partes or { P }     -- bloco (peça partida ao meio ou inteira): vários pedaços num corpo só
  local cols = {}
  for _, Q in ipairs(partes) do cols[#cols + 1] = physics.Collider.Box(Q.h * 2, Q.c - Q.piv, nil, nil, cfg.depurar == 1) end
  local okB, body = pcall(physics.RigidBody, cols, P.kg * cfg.massa)
  if not okB or body == nil then
    if fisicaOk == nil then log('CSP nao deixou criar corpo fisico:', body, '- as pecas ficam so visuais') end
    fisicaOk = false
    return false
  end
  fisicaOk = true
  -- script de pista só lê arquivos da pasta da pista: a cópia fica em <pista>/extension/cj_detritos/<carro>/ (ou
  -- cj_detritos/ direto); a pasta do carro fica por último (script online pode conseguir ler)
  local cid = ac.getCarID(carIndex) or ''
  local dir = (__dirname or '.')
  local pistaExt = ac.getFolder(ac.FolderID.ContentTracks) .. '/' .. (ac.getTrackID() or '') .. '/extension/cj_detritos/'
  local modelos, usado = {}, nil
  for _, Q in ipairs(partes) do
    local tentativas = { dir .. '/cj_detritos/' .. cid .. '/' .. Q.arq, dir .. '/cj_detritos/' .. Q.arq, pistaExt .. Q.arq, pasta .. Q.arq }
    for _, arq in ipairs(tentativas) do
      if not semArquivo[arq] then
        local okM, m = pcall(cena.loadKN5, cena, arq)
        if okM and m ~= nil then modelos[#modelos + 1] = m usado = usado or arq break end
        semArquivo[arq] = true
        log('nao consegui carregar', arq, m)
      end
    end
  end
  local model = modelos[1]
  if model == nil then
    pcall(body.dispose, body)
    return nil      -- nil = desiste desta peça (não tenta de novo a cada 0,3 s)
  end
  local extras = {}
  for k = 2, #modelos do extras[#extras + 1] = modelos[k] end
  pcall(body.setDamping, body, cfg.amortecimento, cfg.amortecimento, true)
  body:setTransformation(W)
  body:setVelocity(vec3())
  model:setTransformationFrom(body)
  for _, m in ipairs(extras) do m:setTransformationFrom(body) end
  no:setVisible(false)
  if #solidas >= cfg.maxPecas then descartarMaisVelha() end
  solidas[#solidas + 1] = { body = body, model = model, extras = extras, id = id, carro = carIndex }
  body:onCollision(function(ci)
    if ci ~= nil then log('carro', ci, 'acertou', id, string.format('%.0f km/h', body:getSpeedKmh())) end
  end)
  log('peca solida:', id, 'do carro', carIndex, 'em', W.position, 'kn5', usado)
  return true
end

-- procura nós de peças soltas dos carros detritos (4 vezes por segundo)
local function tratarNo(no, nome, i, id, P, chave, dt)
  local v = vistos[chave]
  -- isVisible() só vale para malhas (em nó sempre dá false); para nó o certo é isActive()
  local ativo = true
  if no.isActive ~= nil then ativo = no:isActive() end
  if ativo then
    local pos = no:getWorldTransformationRaw().position:clone()
    if v == nil then log('achei peca solta:', nome, 'em', pos) end
    if v ~= nil and v.feito then
      -- já virou sólida: só conta de novo se o nó saiu do lugar (peça nova caindo depois de um reparo)
      if (pos - v.pos):length() > 0.3 then vistos[chave] = { pos = pos, parado = 0, feito = false } end
    elseif v == nil then
      vistos[chave] = { pos = pos, parado = 0, feito = false }
    elseif (pos - v.pos):length() < 0.01 then
      v.parado = v.parado + dt
      if v.parado > 0.3 then
        local r = solidificar(no, i, id, P)
        v.feito = (r ~= false) or (fisicaOk == false)     -- true = sólida; nil = sem cópia, desiste
      end
    else
      v.parado, v.pos = 0, pos
    end
  elseif v ~= nil and not v.feito then
    vistos[chave] = nil
  end
end

-- procura nós de peças soltas (4 vezes por segundo). Os nós ficam DIRETO em carsRoot (esferas criadas pelo script do
-- carro), então basta olhar os filhos diretos: buscar por nome na árvore inteira (findNodes) custava ~400 ms com 18
-- carros no servidor (teste de 23/11).
local carroOk = {}
local tabelaCarro = {}
-- 29/11: o carro solta blocos (P500_SOLTA_<carro>_<id>+<id>+...): junta os pedaços num corpo só
local blocoCache = {}
local function pecaDe(tab, id)
  if not id:find('+', 1, true) then return tab[id] or PECAS[id] end
  local chave = tostring(tab) .. id
  if blocoCache[chave] == nil then
    local partes, kg = {}, 0
    for idp in id:gmatch('[^+]+') do
      local Q = tab[idp] or PECAS[idp]
      if Q ~= nil then partes[#partes + 1] = Q kg = kg + Q.kg end
    end
    blocoCache[chave] = #partes > 0 and { partes = partes, piv = partes[1].piv, c = partes[1].c, h = partes[1].h, kg = kg, arq = partes[1].arq } or false
  end
  return blocoCache[chave] or nil
end
local function procurar(dt)
  local filhos = carsRoot:getChildren()
  local n = filhos:size()
  local cont = {}
  for k = 1, n do
    local nome = filhos:name(k)
    if nome ~= nil and nome:sub(1, 5) == 'P500_' then
      local i, id = nome:match('^P500_SOLTA_(%d+)_(.+)$')
      if i == nil then
        i = nome:match('^P500_WING_FALL_(%d+)$')
        if i ~= nil then id = 'asa' end
      end
      if i ~= nil then
        i = tonumber(i)
        if carroOk[i] == nil then
          local cid = ac.getCarID(i)
          carroOk[i] = cid ~= nil and cid:find(cfg.carros, 1, true) ~= nil
          tabelaCarro[i] = cid ~= nil and PECAS_CARRO[cid] or PECAS     -- rival com tabela própria ou a do Adsumus
        end
        local P = carroOk[i] and pecaDe(tabelaCarro[i], id) or nil
        if P ~= nil then
          cont[nome] = (cont[nome] or 0) + 1
          tratarNo(filhos:at(k), nome, i, id, P, nome .. '#' .. cont[nome], dt)
        end
      end
    end
  end
end

local espera = 3   -- s depois de carregar antes de mexer na cena dos carros
-- sem permissão de física (ex.: script de PISTA online, onde o CSP não libera) o script não faz nada: as peças ficam só
-- visuais, como no script do carro. Online quem faz as peças sólidas é a cópia deste arquivo carregada pelo servidor.
local desligado = physics == nil or physics.allowed == nil or not physics.allowed()
if desligado then log('sem permissao de fisica aqui: script parado (pecas ficam so visuais)') end
function script.update(dt)
  if desligado then return end
  if espera > 0 then espera = espera - dt return end
  local sim = ac.getSim()
  if sim.currentSessionIndex ~= sessao then
    if sessao >= 0 then limparTudo('sessao nova') end
    sessao = sim.currentSessionIndex
  end
  criarMarca()
  procura = procura + dt
  if procura >= 0.25 then
    local passo = procura
    procura = 0
    local ok, err = pcall(procurar, passo)
    if not ok then log('erro:', err) end
  end
  for _, s in ipairs(solidas) do
    if s.model and s.body then
      s.model:setTransformationFrom(s.body)
      for _, m in ipairs(s.extras or {}) do m:setTransformationFrom(s.body) end
    end
  end
end
