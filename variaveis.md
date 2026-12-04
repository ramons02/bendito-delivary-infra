# Variáveis de ambiente

Lista de todas as variáveis que o sistema usa, com a descrição, o ambiente em que valem e se o valor é secreto. Os modelos com valores de exemplo ficam em `env/`.

## Ambientes

| Ambiente | Ramo | Modelo |
|---|---|---|
| Homologação | `dev` | `env/homologacao.env.example` |
| Produção | `main` | `env/producao.env.example` |

Cada ambiente tem o seu próprio banco, as suas próprias senhas e os seus próprios endereços. Nenhum valor é compartilhado entre homologação e produção.

## API (back-end)

| Variável | Obrigatória | Secreta | Descrição |
|---|---|---|---|
| `DB_URL` | sim | não | Endereço JDBC do PostgreSQL, por exemplo `jdbc:postgresql://servidor:5432/bendito_fogao`. |
| `DB_USER` | sim | não | Usuário do banco. |
| `DB_PASSWORD` | sim | sim | Senha do usuário do banco. |
| `SERVER_PORT` | não | não | Porta em que a API escuta. Padrão 8080. |
| `CORS_ORIGENS` | sim | não | Endereços do front-end autorizados a chamar a API, separados por vírgula. |
| `TZ` | não | não | Fuso horário do servidor. Padrão `America/Sao_Paulo`, que define a virada do dia no relatório. |

## Autenticação do administrador (API)

Forma de autenticação confirmada pelo responsável em 02/12/2026: sessão guardada no servidor, cookie `bf_sessao` HttpOnly e um único perfil de administrador, um único perfil de administrador. Desde 04/12/2026 pode haver mais de uma conta de administrador, todas com o mesmo acesso. Com a spec 024, as contas ficam no banco e são mantidas pela configuração do sistema: as três variáveis abaixo só criam as contas iniciais, na primeira subida com o banco sem nenhuma conta. Nesse caso, a API não inicia quando `ADMIN_USUARIO` ou `ADMIN_SENHA_HASH` faltam ou alguma conta está fora da regra, e o log diz qual variável falta, sem mostrar o valor. Com contas no banco, a API sobe sem elas, mudar os valores não altera nenhuma conta e as variáveis podem ser retiradas do serviço.

| Variável | Obrigatória | Secreta | Descrição |
|---|---|---|---|
| `ADMIN_USUARIO` | só na primeira subida | não | Usuário da conta inicial principal, criada quando o banco não tem nenhuma conta, de 1 a 60 caracteres. A API o guarda aparado e em minúsculas. |
| `ADMIN_SENHA_HASH` | só na primeira subida | sim | Resumo BCrypt da senha da conta inicial principal, com 60 caracteres e começando por `$2a$`, `$2b$` ou `$2y$`. Nunca a senha em texto aberto. |
| `ADMIN_CONTAS_EXTRAS` | não | sim | Outras contas iniciais, além da principal, também criadas só quando o banco não tem nenhuma conta: até 10, no formato `usuario:resumo` separadas por `;`, por exemplo `maria:$2b$12$...;joao:$2b$12$...`. Cada usuário segue a regra de `ADMIN_USUARIO` e cada resumo a de `ADMIN_SENHA_HASH`. Usuário repetido ou conta fora da regra impedem a subida. |
| `SESSAO_HORAS` | não | não | Duração da sessão desde a entrada, sem renovar. Inteiro de 1 a 24. Padrão 8. |
| `LOGIN_MAX_TENTATIVAS` | não | não | Tentativas erradas seguidas antes do bloqueio. Inteiro de 1 a 20. Padrão 5. |
| `LOGIN_BLOQUEIO_SEGUNDOS` | não | não | Tempo do bloqueio do login. Inteiro de 1 a 3600. Padrão 30. |
| `SESSAO_COOKIE_SEGURO` | não | não | Marca o cookie da sessão como `Secure`. Padrão `true`. Vale `false` só no desenvolvimento local em `http`; homologação e produção usam o padrão. |

O resumo da senha é gerado fora do repositório, na máquina de quem configura o ambiente, com custo 12:

```
htpasswd -bnBC 12 "" 'a-senha-escolhida' | tr -d ':\n'
```

O comando acima deixa a senha no histórico do terminal. Para evitar isso, rode `htpasswd -nBC 12 ""`, digite a senha quando pedida e retire o `:` do começo da saída. Cada ambiente tem a sua própria senha.

## App (front-end)

| Variável | Obrigatória | Secreta | Descrição |
|---|---|---|---|
| `VITE_API_URL` | sim | não | Endereço base da API. |

Toda variável com prefixo `VITE_` é gravada no código que vai para o navegador e fica visível a qualquer pessoa. Nunca coloque um valor secreto nelas.

## Banco de dados em container

Valem só quando o PostgreSQL rodar em um container. Com um banco gerenciado, essas variáveis não existem.

| Variável | Obrigatória | Secreta | Descrição |
|---|---|---|---|
| `POSTGRES_DB` | sim | não | Nome do banco criado na primeira subida. |
| `POSTGRES_USER` | sim | não | Usuário administrador do banco. |
| `POSTGRES_PASSWORD` | sim | sim | Senha desse usuário. |

Os valores de `POSTGRES_DB`, `POSTGRES_USER` e `POSTGRES_PASSWORD` devem ser os mesmos usados em `DB_URL`, `DB_USER` e `DB_PASSWORD`.

## Regras

* Valores secretos não são gravados em texto aberto neste repositório nem em nenhum outro. Os arquivos `env/*.env.example` trazem só valores de exemplo, e o `.gitignore` impede que um arquivo com valores reais seja enviado por engano.
* Variável nova entra por pull request, junto com a descrição e a marca de secreta ou não, antes de ser usada no código.
* O código usa a variável pelo nome exato desta lista.
* Segredo vazado é trocado, não apenas apagado do histórico.

## Ainda não definidas

Dependem de decisões do responsável do projeto, previstas no Artigo VI da constituição:

* **Hospedagem.** Variáveis específicas do provedor escolhido.
