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

* **Autenticação.** Quando a forma de autenticação for escolhida, entram aqui as variáveis de chave de sessão, a duração da sessão, hoje 8 horas no protótipo, e o limite de tentativas de acesso, hoje 5 tentativas com bloqueio de 30 segundos.
* **Hospedagem.** Variáveis específicas do provedor escolhido.
