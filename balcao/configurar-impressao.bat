@echo off
rem Abre o caixa do Bendito Fogao com a janela de impressao, para a primeira configuracao.
set ENDERECO=https://bendito-fogao-homolog.vercel.app
set CHROME=%ProgramFiles%\Google\Chrome\Application\chrome.exe
if not exist "%CHROME%" set CHROME=%ProgramFiles(x86)%\Google\Chrome\Application\chrome.exe
if not exist "%CHROME%" set CHROME=%LocalAppData%\Google\Chrome\Application\chrome.exe
start "" "%CHROME%" --user-data-dir="%LocalAppData%\BenditoFogaoCaixa" --app=%ENDERECO%
