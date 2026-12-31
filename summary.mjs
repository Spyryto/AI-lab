export function summarize(events) {
  // Aggiornare uno stato conserva l'ordine del primo inserimento nella Map.
  const statusById = new Map();

  for (const { id, type } of events) {
    switch (type) {
      case 'start':
        statusById.set(id, 'running');
        break;
      case 'success':
        statusById.set(id, 'succeeded');
        break;
      case 'failure':
        statusById.set(id, 'failed');
        break;
    }
  }

  return Array.from(statusById, ([id, status]) => ({ id, status }));
}
