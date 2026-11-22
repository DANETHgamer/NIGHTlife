# NIGHTlife

Plataforma de vida noturna e eventos.

## Visão geral

O site é uma aplicação web estática em HTML, CSS e JavaScript. O Supabase fornece autenticação, PostgreSQL, Row Level Security (RLS), funções RPC e armazenamento de fotos. A interface não possui etapa de compilação nem dependências npm neste momento.

## Estrutura

- Páginas HTML na raiz: catálogo, cadastro, autenticação, painéis e eventos.
- `supabase/functions/`: Edge Functions.
- `supabase/migrations/`: alterações SQL versionadas.
- `docs/`: arquitetura, segurança e operação.

## Executar para desenvolvimento

Abra a pasta com um servidor estático local (por exemplo, a extensão Live Server do VS Code). Não é necessário instalar dependências npm. O projeto utiliza a URL do Supabase e uma chave publicável no navegador; essa chave é pública por natureza e a proteção real depende de RLS. **Nunca** coloque uma chave secreta ou `service_role` em páginas HTML, JavaScript público ou no Git.

## Banco e migrações

Consulte [docs/OPERACAO.md](docs/OPERACAO.md) antes de aplicar SQL. Migrações de segurança recentes foram adicionadas em `supabase/migrations`. As migrações históricas já existentes no repositório não correspondem integralmente ao histórico registrado pelo Supabase; não recrie um ambiente novo executando todos os arquivos sem primeiro reconciliar a linha de base.

## Segurança e arquitetura

- [Visão de arquitetura](docs/ARQUITETURA.md)
- [Operação, publicação e migrações](docs/OPERACAO.md)
- [Controles e pendências de segurança](docs/SEGURANCA.md)

## Pagamentos e localização

O fluxo de Pix é manual, sem confirmação automática de pagamento. A área do proprietário gera QR Code e código Pix copia e cola de R$ 9,99 para a chave oficial configurada; o Administrador Supremo ainda confirma o recebimento antes de renovar o plano. O cadastro e a edição de estabelecimentos usam endereço e cidade, sem mapa. A vitrine mostra o endereço informado e oferece um botão para abrir a rota no Google Maps. Consulte a documentação de arquitetura antes de escolher um gateway; credenciais privadas ficam no backend/Edge Function.

## Aplicativo instalável

O NIGHTlife pode ser instalado como aplicativo no Android pelo site publicado em HTTPS. No Chrome, abra https://danethgamer.github.io/NIGHTlife/, use o menu do navegador e escolha **Instalar app** ou **Adicionar à tela inicial**.

A página inicial mostra um QR Code para abrir o NIGHTlife em outro celular. O QR é gerado localmente no navegador com a biblioteca qrcode-generator, distribuída sob a licença MIT incluída em vendor/qrcode-generator.LICENSE.

O site inclui título e descrição para mecanismos de busca, um sitemap em https://danethgamer.github.io/NIGHTlife/sitemap.xml e uma indicação desse sitemap em robots.txt. A indexação e a posição nos resultados dependem do Google e podem levar um tempo; não há como garantir que o site apareça imediatamente ao pesquisar apenas “NIGHTlife”.

O manifesto e o registro do service worker usam caminhos relativos para funcionar sob o prefixo /NIGHTlife/ do GitHub Pages e também em uma hospedagem servida na raiz. O modo offline guarda apenas a página inicial, o manifesto e os ícones. As demais páginas são carregadas pela rede; respostas do Supabase, incluindo autenticação, banco, funções e armazenamento, nunca são armazenadas pelo service worker. Login, catálogo de dados, pagamentos, mapas e painéis continuam precisando de conexão.

A instalação exige HTTPS (ou localhost durante o desenvolvimento). Atualizações do app são entregues pelo navegador quando o site publicado e o service worker mudarem.

