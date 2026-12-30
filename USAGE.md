# AI-lab 0.1 — sviluppo

## Windows (Firefox + Node.js 22 + Codex CLI)

1. Scarica `ai-lab-windows-dev` dagli artifact della CI e scompatta lo ZIP in una cartella stabile.
2. Esegui `install.bat`. Registra il native host per l'utente Windows corrente, senza privilegi amministrativi. Se sposti la cartella, riesegui l'installer.
3. In Firefox apri `about:debugging#/runtime/this-firefox`, scegli **Carica componente aggiuntivo temporaneo** e seleziona `extension/manifest.json`.
4. Apri la sidebar **AI-lab**, indica la directory di lavoro e il prompt, poi premi **Avvia**. Mantieni aperta la sidebar durante l'esecuzione.

Se Codex non viene rilevato, in Configurazione indica il percorso assoluto di `codex.js` (installazione npm) o `codex.exe`. Non usare i wrapper `.cmd`/`.bat`. Il runner verifica i flag con `codex exec --help`; il supporto Cloud, modello e ambiente dipende dalla CLI installata. Si usa l'autenticazione e la configurazione della CLI esistente.

La versione temporanea va ricaricata dopo il riavvio di Firefox. Non è firmata. Non legge né invia messaggi a ChatGPT.

## Test senza utilizzare Codex

Nella sidebar usa come directory di lavoro la cartella del pacchetto, come percorso Codex il file `diagnostics/fake-codex.js` (percorso assoluto), e come prompt `prova`. Lascia Cloud disattivato. Premendo **Avvia** dovrai vedere `Completato` e `Risultato: prova`. Il programma simulato non contatta OpenAI. Ripristina il percorso Codex prima di un incarico reale.

## Stato e log

Il runner accetta un solo task per volta e salva i dati in `~/.ai-lab/tasks/<id>/`: `state.json`, `stdout.log`, `stderr.log`. I log possono contenere dati riservati: non pubblicarli. La sidebar mostra solo le code dei log e del risultato. Il completamento richiede un evento terminale riconosciuto; altrimenti lo stato resta sconosciuto. Se la sidebar si chiude, il processo locale può essere interrotto e il task Cloud può continuare. Verifica Codex prima di confermare lo sblocco.

## CLI (facoltativa)

`node runner.js start config.json`, `node runner.js status`, `node runner.js result`.

Esempio `config.json` (tutti i campi richiesti; stringhe vuote = default):

```json
{
  "directory": "C:\\projects\\AI-lab",
  "prompt": "Analizza il repository senza modificarlo",
  "codexPath": "",
  "model": "",
  "cloud": false,
  "environment": ""
}
```

Dopo un'interruzione, solo dopo aver verificato che il task non sia più attivo: `node runner.js acknowledge --confirmed`.

## Sviluppo

Dalla radice del repo, con Haxe 4.3.7 e Node.js 22: `haxe build.hxml`, `node build/test.js`, `node build/package.js`. Nessun account Codex richiesto per i test.
