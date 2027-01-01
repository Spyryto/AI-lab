# Direttive operative

- Codice leggibile, non compresso né minificato (anche negli output JavaScript del progetto). Preferisci nomi espliciti e struttura chiara alla brevità artificiale.
- Commenta il codice dove serve a spiegare motivazioni, vincoli e passaggi non ovvi; non ripetere ciò che il codice già dice.
- Nei workflow CI, documenta con commenti chiari lo scopo dei passaggi, le dipendenze e le scelte non ovvie.
- Scrivi la logica del tooling in Haxe. Shell e batch servono solo per bootstrap e orchestrazione di comandi; niente logica applicativa, trasformazione dati o script di build complessi in shell.
- Ogni build distribuita (anche per collaudo) ha un numero di versione univoco. Incrementa la versione prima di distribuire una build modificata; non riutilizzare numeri già consegnati.

Queste regole governano il laboratorio e il Task Runner. Gli output degli esperimenti controllati seguono esclusivamente il prompt assegnato.
