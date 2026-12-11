#!/usr/bin/env bash
# Comandos falsos dos testes da produção (spec 025). Lido com "source" por cada testar-*.sh.
#
# falsos_preparar        cria a pasta dos falsos, põe na frente do PATH os falsos de docker, curl, ssh, tar, age, pg_dump,
#                        pg_restore, psql, systemd-cat e git, e zera o registro. Cada chamada fica numa linha de
#                        $FALSOS_REGISTRO: "<comando> <argumentos>".
# falso_regra <comando> <padrão> <código> [saída] [vezes]
#                        quando os argumentos casam com o padrão (glob do Bash), o falso escreve a saída (texto com
#                        escapes de printf %b, ou @arquivo para copiar um arquivo) e sai com o código. Com "vezes", a
#                        regra só vale para as primeiras chamadas que casam. A primeira regra que casa vence.
# falso_real <comando>   o falso registra a chamada e repassa ao comando real (usado com tar).
#
# Sem regra que case, o falso sai com 0 e sem saída, menos os comportamentos próprios:
#   age          -o <saída> grava "age-falso" seguido da entrada; -d tira a primeira linha.
#   pg_dump      --file <saída> grava "dump-falso".
#   systemd-cat  registra cada linha da entrada como "systemd-cat: <linha>".
#   docker       consome a entrada quando é exec ou run -i.
# Quando PGOPTIONS está definida, o registro acrescenta "[PGOPTIONS=<valor>]".

falsos_preparar() {
  FALSOS_DIR=$(mktemp -d)
  FALSOS_REGISTRO="$FALSOS_DIR/registro"
  export FALSOS_DIR FALSOS_REGISTRO
  mkdir -p "$FALSOS_DIR/bin" "$FALSOS_DIR/regras" "$FALSOS_DIR/reais" "$FALSOS_DIR/contas"
  : > "$FALSOS_REGISTRO"
  local comando
  for comando in docker curl ssh tar age pg_dump pg_restore psql systemd-cat git; do
    if [ -z "${FALSOS_PATH_ORIGINAL:-}" ]; then
      FALSOS_PATH_ORIGINAL=$PATH
    fi
    command -v "$comando" > /dev/null 2>&1 && PATH=$FALSOS_PATH_ORIGINAL command -v "$comando" > "$FALSOS_DIR/reais/$comando" || true
    falso_escrever "$comando"
  done
  export FALSOS_PATH_ORIGINAL
  PATH="$FALSOS_DIR/bin:$FALSOS_PATH_ORIGINAL"
  export PATH
}

falsos_limpar() {
  if [ -n "${FALSOS_DIR:-}" ]; then
    rm -rf "$FALSOS_DIR"
  fi
  if [ -n "${FALSOS_PATH_ORIGINAL:-}" ]; then
    PATH=$FALSOS_PATH_ORIGINAL
  fi
}

# Zera o registro e as regras, mantendo os falsos.
falsos_zerar() {
  : > "$FALSOS_REGISTRO"
  rm -f "$FALSOS_DIR/regras/"* "$FALSOS_DIR/contas/"* "$FALSOS_DIR/bin/"*.real
}

falso_regra() {
  printf '%s\t%s\t%s\t%s\n' "$2" "$3" "${4:-}" "${5:-}" >> "$FALSOS_DIR/regras/$1"
}

falso_real() {
  : > "$FALSOS_DIR/bin/$1.real"
}

falso_escrever() {
  local alvo="$FALSOS_DIR/bin/$1"
  cat > "$alvo" <<'FALSO'
#!/usr/bin/env bash
nome=$(basename "$0")
# Uma única escrita por chamada, para chamadas ao mesmo tempo (num pipe) não se misturarem no registro.
linha_reg="$nome"
for a in "$@"; do linha_reg+=" $a"; done
if [ -n "${PGOPTIONS:-}" ]; then linha_reg+=" [PGOPTIONS=$PGOPTIONS]"; fi
printf '%s\n' "$linha_reg" >> "$FALSOS_REGISTRO"

if [ -e "$FALSOS_DIR/bin/$nome.real" ] && [ -s "$FALSOS_DIR/reais/$nome" ]; then
  exec "$(cat "$FALSOS_DIR/reais/$nome")" "$@"
fi

consumir() { [ -t 0 ] || cat > /dev/null 2>&1 || true; }
args="$*"
regras="$FALSOS_DIR/regras/$nome"
if [ -f "$regras" ]; then
  n=0
  while IFS=$'\t' read -r padrao codigo saida vezes; do
    n=$((n + 1))
    # shellcheck disable=SC2053
    if [[ "$args" == $padrao ]]; then
      if [ -n "$vezes" ]; then
        conta="$FALSOS_DIR/contas/$nome.$n"
        usadas=$(cat "$conta" 2>/dev/null || echo 0)
        [ "$usadas" -lt "$vezes" ] || continue
        echo $((usadas + 1)) > "$conta"
      fi
      case "$nome" in
        docker) case "$args" in *" exec "* | exec* | *"run -i"*) consumir ;; esac ;;
        age | systemd-cat | ssh) consumir ;;
      esac
      if [[ "$saida" == @* ]]; then
        cat "${saida#@}"
      elif [ -n "$saida" ]; then
        printf '%b' "$saida"
      fi
      exit "$codigo"
    fi
  done < "$regras"
fi

case "$nome" in
  age)
    saida_arq=""; decifrar=0; entrada=""
    while [ "$#" -gt 0 ]; do
      case "$1" in
        -o) saida_arq=$2; shift ;;
        -d) decifrar=1 ;;
        -R | -i | -r) shift ;;
        -*) ;;
        *) entrada=$1 ;;
      esac
      shift
    done
    if [ "$decifrar" = 1 ]; then
      if [ -n "$entrada" ]; then tail -n +2 "$entrada"; else tail -n +2; fi > "${saida_arq:-/dev/stdout}"
    else
      { echo age-falso; cat; } > "${saida_arq:-/dev/stdout}"
    fi
    ;;
  pg_dump)
    while [ "$#" -gt 0 ]; do
      case "$1" in
        --file) echo dump-falso > "$2"; shift ;;
        --file=*) echo dump-falso > "${1#--file=}" ;;
      esac
      shift
    done
    ;;
  systemd-cat)
    while IFS= read -r linha; do echo "systemd-cat: $linha" >> "$FALSOS_REGISTRO"; done
    ;;
  docker)
    case "$args" in *" exec "* | exec* | *"run -i"*) consumir ;; esac
    ;;
  ssh)
    consumir
    ;;
esac
exit 0
FALSO
  chmod +x "$alvo"
}

# Apoio às conferências dos testes.
FALHAS=0
ok() { echo "ok:    $1"; }
falha() {
  echo "FALHA: $1"
  FALHAS=$((FALHAS + 1))
}
confere() {  # <descrição> <comando...>: ok se o comando der certo
  local descricao=$1
  shift
  if "$@"; then ok "$descricao"; else falha "$descricao"; fi
}
registro_tem() { grep -qF -- "$1" "$FALSOS_REGISTRO"; }
registro_nao_tem() { ! grep -qF -- "$1" "$FALSOS_REGISTRO"; }
# Linha da primeira chamada que contém o texto (0 se nenhuma).
linha_de() { grep -nF -- "$1" "$FALSOS_REGISTRO" | head -n 1 | cut -d: -f1 | grep . || echo 0; }
terminar() {
  echo "$(basename "$0"): $FALHAS falha(s)."
  [ "$FALHAS" -eq 0 ]
}
