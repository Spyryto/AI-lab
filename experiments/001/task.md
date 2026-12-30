# Compito 001 — Sintesi degli eventi

In JavaScript (Node 22), implementa `summarize(events)` in `summary.mjs` come export nominato.

- Input: array di oggetti con `id` (stringa non vuota) e `type` (stringa).
- Tipi riconosciuti: `start` → `running`, `success` → `succeeded`, `failure` → `failed`. Ignora gli altri tipi.
- Output: array di oggetti `{id, status}`, nell'ordine della prima occorrenza riconosciuta di ogni ID. L'ultimo evento riconosciuto determina lo stato.
- Non modificare l'input.

Scrivi `USAGE.md` con un esempio d'uso, il comportamento della funzione e il comando per eseguire i test.

Esegui `node --test summary.test.mjs`. Non modificare i test.
