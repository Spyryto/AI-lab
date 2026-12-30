# AI-lab

Esperimenti riproducibili per migliorare codice, documentazione e collaborazione con le AI.

## Metodo

1. Stesso compito e stessi test; cambia una sola direttiva alla volta.
2. Esegui ogni variante in una sessione nuova, in copie isolate, con modello e impostazioni uguali. Non mostrare all'agente le altre varianti.
3. Registra prompt, modello, impostazioni, esito dei test, tempo, token (se disponibili), righe di codice e parole della documentazione.
4. Confronta gli output senza indicare la variante: chiarezza, semplicità, accoppiamento, informazioni utili. I test devono passare; meno righe non significa necessariamente meglio.
5. Conserva solo le direttive che migliorano i risultati su più compiti.

## Esperimenti

- [001 — Sintesi degli eventi](experiments/001/task.md): prompt base contro una direttiva di concisione.

## Task Runner

Automatizzare gli esperimenti e l'esecuzione di incarichi Codex, senza dipendenze da Mira. Prima un confronto manuale, poi automazione delle operazioni ripetitive.
