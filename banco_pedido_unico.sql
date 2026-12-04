-- ════════════════════════════════════════════════════════════════════
--  PASSO 2 de 2 — UM NÚMERO DE PEDIDO, UM PEDIDO SÓ
--
--  Rode banco_duplicados_listar.sql antes. Se ainda houver número
--  repetido na base, o comando abaixo FALHA com
--
--     ERROR: could not create unique index ...
--     DETAIL: Key (upper(btrim(numero)))=(311166651) is duplicated.
--
--  Isso não estraga nada — o índice simplesmente não é criado. Apague a
--  linha repetida pelo ADM e rode de novo.
--
--  A tela do ADM já leva para a edição quando o número existe, mas tela
--  é conveniência: duas pessoas salvando no mesmo instante, ou uma aba
--  velha aberta, passam por ela. Quem impede de verdade é este índice.
-- ════════════════════════════════════════════════════════════════════


-- ── O índice ────────────────────────────────────────────────────────
-- upper(btrim(...)): " 311166651 " e "311166651" são o mesmo pedido.
--
-- Só vale para número preenchido. Registro antigo sem número não é
-- duplicata de outro sem número — seriam todos "iguais" entre si, e o
-- índice nasceria morto.
--
-- Cancelado fica de fora: pedido cancelado que voltar pode ser lançado
-- de novo com o mesmo número. É a mesma regra que a tela segue.
--
-- "is distinct from" e não "<>": status vazio tem que contar como vivo,
-- e em SQL "nulo <> 'CANCELADO'" não é verdadeiro — é nulo. Com "<>" o
-- pedido sem etapa escaparia do índice.

create unique index if not exists rastreio_pedidos_numero_uq
  on public.rastreio_pedidos (upper(btrim(numero)))
  where coalesce(btrim(numero), '') <> ''
    and status is distinct from 'CANCELADO';


-- ── Conferir que entrou ─────────────────────────────────────────────
-- Tem que voltar uma linha, com o nome rastreio_pedidos_numero_uq.

select indexname, indexdef
from pg_indexes
where schemaname = 'public'
  and tablename  = 'rastreio_pedidos'
  and indexname  = 'rastreio_pedidos_numero_uq';


-- ── Para desfazer, se um dia precisar ───────────────────────────────
-- drop index if exists public.rastreio_pedidos_numero_uq;
--
-- O CRM continua livre de propósito: um CRM pode cobrir vários pedidos,
-- e a tela do cliente mostra todos juntos sob "CRM 41198". Travar o CRM
-- acabaria com isso.
