```js
import { summarize } from './summary.mjs';

summarize([
  { id: 'a', type: 'start' },
  { id: 'a', type: 'success' },
]);
// [{ id: 'a', status: 'succeeded' }]
```

`summarize` lascia invariato l’input e restituisce un risultato per ID
nell’ordine del primo evento riconosciuto. L’ultimo evento riconosciuto
determina lo stato (`start` → `running`, `success` → `succeeded`,
`failure` → `failed`). Gli altri tipi vengono ignorati.

Per eseguire i test con Node.js 22 usa `node --test summary.test.mjs`.
