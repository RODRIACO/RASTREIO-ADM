-- ════════════════════════════════════════════════════════════════════
--  PASSO 1 de 2 — LISTAR OS PEDIDOS REPETIDOS
--  Este arquivo não muda nada. Ele só mostra.
--
--  O índice único (passo 2, banco_pedido_unico.sql) NÃO é criado
--  enquanto houver número repetido na base — o banco recusa. Então
--  primeiro se olha o que já está repetido, decide-se qual linha fica,
--  e só depois o índice entra.
--
--  Cancelado não conta como repetição: pedido cancelado que voltar pode
--  ser lançado de novo com o mesmo número. As duas consultas abaixo
--  seguem essa mesma regra, igual ao índice do passo 2.
-- ════════════════════════════════════════════════════════════════════


-- ── 1. Quais números estão repetidos, e quantas vezes ───────────────
-- Se não voltar nenhuma linha, não há nada a limpar: pode ir direto
-- para o passo 2.

select upper(btrim(p.numero))                            as numero,
       count(*)                                          as quantas,
       string_agg(p.id::text, ', ' order by p.criado_em) as ids
from public.rastreio_pedidos p
where coalesce(btrim(p.numero), '') <> ''
  and p.status is distinct from 'CANCELADO'
group by 1
having count(*) > 1
order by count(*) desc, 1;


-- ── 2. As linhas em si, para escolher qual fica ─────────────────────
-- Rode esta separado da de cima (o editor do Supabase mostra só o
-- resultado da última consulta).
--
-- A coluna "documentos" diz quantos anexos cada linha tem. Na dúvida,
-- fica a que tem documento anexado e some a que está vazia.

with repetidos as (
  select upper(btrim(numero)) as chave
  from public.rastreio_pedidos
  where coalesce(btrim(numero), '') <> ''
    and status is distinct from 'CANCELADO'
  group by 1
  having count(*) > 1
)
select p.id,
       p.numero,
       p.cliente,
       regexp_replace(coalesce(p.descricao, ''), '\D', '', 'g') as crm,
       p.status,
       p.previsao,
       p.criado_em::date                                        as lancamento,
       (select count(*) from public.rastreio_anexos a where a.pedido_id = p.id) as documentos
from public.rastreio_pedidos p
join repetidos r on r.chave = upper(btrim(p.numero))
where p.status is distinct from 'CANCELADO'
order by upper(btrim(p.numero)), p.criado_em;


-- ── 3. Como apagar a linha que sobra ────────────────────────────────
-- NÃO apague por SQL. Apague pelo próprio ADM:
--
--   Editar Pedido → busque o número → clique na linha certa na tabela
--   → botão Excluir → digite EXCLUIR
--
-- É mais seguro: o ADM cuida também do arquivo que ficaria órfão no
-- bucket, e a tabela já mostra lado a lado as duas linhas, com a data
-- de lançamento e os documentos de cada uma, para não apagar a errada.
