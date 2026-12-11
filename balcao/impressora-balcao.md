# Impressora do balcão: Epson TM-T88V

O cupom e a comanda do sistema saem em largura de 80 mm, a largura da bobina da Epson TM-T88V. O sistema usa a janela de impressão do navegador, então basta a impressora estar instalada no computador do balcão. Os passos abaixo são feitos uma vez só.

## 1. Papel

1. Abra a tampa pela alavanca do lado direito.
2. Coloque uma bobina térmica de 80 mm de largura, com o papel saindo por baixo, voltado para a frente.
3. Feche a tampa. A luz Paper apaga.
4. Segure o botão Feed por um instante e confira que o papel avança.

Luz Paper acesa quer dizer bobina no fim ou sem bobina. Luz Error acesa quer dizer tampa aberta ou papel enroscado.

## 2. Driver no Windows

1. Baixe no site da Epson o Epson Advanced Printer Driver (APD) da TM-T88V e instale.
2. Na instalação, escolha a conexão usada pela impressora: USB, rede (cabo de rede ligado atrás) ou serial.
3. Em Configurações do Windows, Impressoras, deixe a TM-T88V como impressora padrão.
4. Em Preferências de impressão da TM-T88V, escolha o papel Roll Paper 80 x 297 mm e ligue o corte do papel ao fim do documento.
5. Imprima uma página de teste pelo Windows.

## 3. Primeira impressão pelo sistema

Dê dois cliques em `configurar-impressao.bat`. Ele abre o sistema numa janela própria do Chrome, com a janela de impressão normal.

1. Entre no sistema, abra um pedido e toque em Imprimir.
2. Na janela do Chrome, escolha a TM-T88V, deixe as margens em Padrão e desmarque Cabeçalhos e rodapés.
3. Imprima. O Chrome guarda essas escolhas para essa janela própria.
4. Feche a janela.

## 4. Uso no dia a dia: um clique só

Dê dois cliques em `caixa-bendito-fogao.bat` (ou crie um atalho dele na área de trabalho). Ele abre o sistema na mesma janela própria, com a impressão direta: ao tocar em Imprimir, o cupom sai na impressora padrão, sem abrir a janela de impressão.

Para a impressão direta funcionar, feche antes qualquer outra janela aberta por esses dois arquivos.

Os dois arquivos abrem a produção, `https://bendito-fogao.vercel.app`, desde a troca de domingo (spec 025, passo 8 do roteiro da troca). Antes disso abriam a homologação, `https://bendito-fogao-homolog.vercel.app`. Como o endereço mudou, o Chrome trata a produção como um endereço novo: na primeira vez depois da troca, abra `configurar-impressao.bat` e confirme a impressora padrão antes de usar `caixa-bendito-fogao.bat`. Retire também os favoritos da homologação do computador do balcão.

## Pelo celular

O celular não imprime direto na TM-T88V. O Android só mostra impressoras para as quais tem um serviço de impressão instalado. Se a impressora estiver ligada na rede, dá para testar um aplicativo de serviço de impressão para impressora de cupom, com o celular no mesmo Wi-Fi. O uso previsto é imprimir pelo computador do balcão.
