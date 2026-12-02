-- ============================================================
-- Tres caixas de documento por pedido: CRM, NF e FORMULARIO
-- Projeto Supabase: vgcwzfeucfkaawwwhvjo  (SQL Editor > New query)
--
-- Ate agora era um documento por pedido: a CRM saia quando a NF
-- entrava. Agora sao tres caixas, uma de cada tipo, e cada caixa guarda
-- um documento - mandar outro na mesma caixa substitui so aquele.
--
-- CRM e NF continuam em PDF. O FORMULARIO e foto, entao o bucket passa
-- a aceitar JPG e PNG tambem.
--
-- Nada e apagado por este arquivo.
-- Rodar de novo nao faz mal.
-- ============================================================


-- ------------------------------------------------------------
-- 1. A coluna que diz de que caixa e o documento
--
--    Entra sem valor, para o passo 2 distinguir o que ja existia do
--    que vier depois. So no fim ela ganha o padrao e o not null.
-- ------------------------------------------------------------
alter table public.rastreio_anexos
  add column if not exists tipo text;


-- ------------------------------------------------------------
-- 2. O que ja esta no banco vai para a caixa certa
--
--    Nome comecando com CRM e CRM; todo o resto e NF, que e o que o
--    sistema guardava antes. Formulario nenhum existe ainda.
--
--    So mexe em linha sem tipo, entao rodar de novo nao reclassifica
--    nada que voce tenha ajustado depois.
-- ------------------------------------------------------------
update public.rastreio_anexos
   set tipo = case when upper(btrim(nome)) like 'CRM%' then 'CRM' else 'NF' end
 where tipo is null;

alter table public.rastreio_anexos alter column tipo set default 'NF';
alter table public.rastreio_anexos alter column tipo set not null;

alter table public.rastreio_anexos
  drop constraint if exists rastreio_anexos_tipo_ok;
alter table public.rastreio_anexos
  add constraint rastreio_anexos_tipo_ok check (tipo in ('CRM','NF','FORMULARIO'));


-- ------------------------------------------------------------
-- 3. Uma caixa, um documento
--
--    E este indice que faz a substituicao funcionar: o ADM manda o
--    documento novo com "upsert", e o banco troca o conteudo da caixa
--    em vez de criar uma segunda linha.
--
--    Se este passo falhar por chave duplicada, e porque algum pedido
--    tem dois documentos do mesmo tipo. Para achar quais:
--
--    select pedido_id, tipo, count(*) from public.rastreio_anexos
--     group by 1,2 having count(*) > 1;
-- ------------------------------------------------------------
create unique index if not exists rastreio_anexos_pedido_tipo_uq
  on public.rastreio_anexos (pedido_id, tipo);


-- ------------------------------------------------------------
-- 4. O bucket passa a aceitar foto
--
--    CRM e NF continuam em PDF; o formulario entra como JPG ou PNG.
--    HEIC de iPhone fica de fora de proposito: o Chrome e o Windows
--    nao abrem, e o cliente e quem descobriria isso.
-- ------------------------------------------------------------
update storage.buckets
   set allowed_mime_types = array['application/pdf','image/jpeg','image/png'],
       file_size_limit    = 10485760
 where id = 'rastreio-nf';


-- ------------------------------------------------------------
-- 5. A consulta publica passa a dizer de que caixa e cada documento
--
--    Ganha "tipo" dentro de anexos, e a lista ja vem na ordem
--    CRM, NF, formulario - a tela do cliente so desenha.
--
--    A funcao tem colunas fixas, entao precisa ser recriada. Sao
--    alguns segundos; uma consulta que caia nesse instante falha e
--    basta tentar de novo.
-- ------------------------------------------------------------
drop function if exists public.rastreio_consultar(text);

create function public.rastreio_consultar(p_numero text)
returns table (
  numero         text,
  cliente        text,
  descricao      text,
  status         text,
  producao_em    timestamptz,
  agendado_em    timestamptz,
  pronto_em      timestamptz,
  transito_em    timestamptz,
  entregue_em    timestamptz,
  cancelado_em   timestamptz,
  previsao       date,
  localizacao    text,
  recebido_por   text,
  transportadora text,
  motorista      text,
  telefone       text,
  nota_fiscal    text,
  observacao     text,
  nf_arquivo     text,
  nf_link        text,
  anexos         jsonb
)
language sql stable security definer set search_path = public as $fn$
  with termo as (
    select btrim(coalesce(p_numero, ''))                         as texto,
           regexp_replace(coalesce(p_numero, ''), '\D', '', 'g') as digitos
  )
  select p.numero, p.cliente, p.descricao, p.status,
         p.producao_em, p.agendado_em, p.pronto_em, p.transito_em, p.entregue_em,
         p.cancelado_em,
         p.previsao, p.localizacao, p.recebido_por,
         p.transportadora, p.motorista, p.telefone,
         p.nota_fiscal, p.observacao, p.nf_arquivo, p.nf_link,
         coalesce((
           select jsonb_agg(
                    jsonb_build_object('nome', a.nome, 'arquivo', a.arquivo,
                                       'link', a.link, 'tipo', a.tipo)
                    order by case a.tipo when 'CRM' then 1 when 'NF' then 2 else 3 end,
                             a.criado_em
                  )
           from public.rastreio_anexos a
           where a.pedido_id = p.id and a.publico
         ), '[]'::jsonb)
  from public.rastreio_pedidos p, termo t
  where (
          -- pelo numero do pedido, como sempre foi
          upper(btrim(p.numero)) = upper(t.texto)
          -- ou pela CRM: a sequencia de digitos inteira dentro da descricao,
          -- nunca grudada em outro numero ("138858" nao responde por "38858")
          or (
            char_length(t.digitos) >= 5
            and p.descricao ~ ('(^|[^0-9])' || t.digitos || '([^0-9]|$)')
          )
        )
    and p_numero ~ '[0-9]'
    and char_length(p_numero) <= 40
  order by p.criado_em, p.id
  limit 50;
$fn$;

revoke all on function public.rastreio_consultar(text) from public;
grant execute on function public.rastreio_consultar(text) to anon, authenticated;


-- ------------------------------------------------------------
-- 6. Conferencia
-- ------------------------------------------------------------
-- select tipo, count(*) from public.rastreio_anexos group by 1 order by 1;
-- select id, allowed_mime_types, file_size_limit from storage.buckets where id = 'rastreio-nf';
-- select numero, anexos from public.rastreio_consultar('304061768');
