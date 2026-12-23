# Banco de dados histórico
Os dois SQLs são cópias históricas da base V6 e da moderação V7. Não são migrações atuais e NÃO devem ser executados automaticamente no banco em produção. O banco existente tem ajustes manuais posteriores de RLS, privilégios e perfis. Antes de qualquer migração, exporte o esquema atual e revise em ambiente de teste.
A publicação Netlify não executa SQL e só disponibiliza dist/.
