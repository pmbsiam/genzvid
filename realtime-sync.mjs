export function subscribeCollectionRealtime(client, channelName, collectionPath, onChange, delayMs = 120) {
  if (!client?.channel || !client?.removeChannel || typeof onChange !== "function") {
    throw new Error("Realtime client is unavailable.");
  }
  const path = String(collectionPath || "").replace(/^\/+|\/+$/g, "");
  const parts = path.split("/");
  if (!path || parts.length % 2 !== 1 || parts.some(part => !/^[A-Za-z0-9_@.-]{1,210}$/.test(part))) {
    throw new Error("Invalid realtime collection path.");
  }
  let timer = null;
  const channel = client.channel(channelName)
    .on("postgres_changes", {
      event: "*",
      schema: "public",
      table: "gen_documents",
      filter: "collection_path=eq." + path
    }, () => {
      clearTimeout(timer);
      timer = setTimeout(onChange, delayMs);
    })
    .subscribe();
  return () => {
    clearTimeout(timer);
    client.removeChannel(channel);
  };
}
