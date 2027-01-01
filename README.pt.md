# MiniTube

*[English](README.md)*

Um player de YouTube leve para Macs antigos, nos quais o navegador engasga. É um app nativo pequeno (Objective-C, AVPlayer), sem navegador embutido e sem dependências.

- Toca vídeos e listas a partir de uma URL colada ou de uma pesquisa, com miniaturas e auto-play.
- Faixas de áudio (original ou dublada) e legendas, com tamanho, cor, fundo e posição ajustáveis.
- Copia a URL do vídeo, do início ou da posição atual.
- Tela cheia com barras que só aparecem sob o mouse.
- Controle remoto opcional por um celular na mesma rede, pareado por QR code.
- Login opcional no Google, para ver suas listas e vídeos curtidos.
- Português, inglês e espanhol, conforme o idioma do sistema.

Desenvolvido e testado num iMac de 2007 (Core 2 Duo, 4 GB, OS X 10.11.6). Deve funcionar em outros Macs, mas isso não foi testado. Transmissões ao vivo e vídeos com restrições do YouTube podem não tocar.

## Compilar

É preciso ter o OS X 10.11 ou mais novo e o compilador da Apple (a versão usada é o Xcode 8).

```sh
make            # gera build/MiniTube.app
make test       # testes unitários, sem usar a internet
make install    # copia para /Applications, substituindo a versão anterior
```

Se o firewall do OS X estiver ligado e você for usar o controle pelo celular, rode `tools/sign.sh create` uma vez, antes do `make install`. Ele cria um certificado gratuito, guardado só no seu Mac em `~/.minitube-sign`, para o firewall não tratar cada compilação como um app novo.

## Controle pelo celular

Vem desligado. Clique no botão de celular e leia o QR code com um celular na mesma rede. Se o OS X perguntar, permita as conexões de entrada.

Só são aceitos endereços de redes privadas, e os comandos exigem o segredo contido no QR code. A comunicação é HTTP, sem criptografia: use só em redes de confiança.

## Login no Google

Todo o resto funciona sem ele. O Google exige que cada app tenha o próprio cliente OAuth, e nenhum vem incluído aqui. Crie o seu no [console do Google Cloud](https://console.cloud.google.com/auth/clients), com a YouTube Data API v3 ativada e o tipo "TVs and Limited Input devices", e escolha o arquivo JSON quando o app pedir. O acesso é somente de leitura. Nunca coloque esse arquivo no git.

## Observações

Este projeto não tem ligação com o YouTube nem com o Google. Ele usa interfaces do YouTube que não são documentadas e podem parar de funcionar a qualquer momento. Verifique se o seu uso respeita os termos do YouTube.

Licença: [MIT](LICENSE).
