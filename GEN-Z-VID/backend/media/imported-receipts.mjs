// Exact fingerprints from the owner-supplied, completed Firebase export. No signing keys are shared.
const approved=new Set(["dd70115b69ea19f0b7b0bf99c0aea62463354c4a60cfabbcc47a87273ae1f4d4"]);
export async function importedReceipt(asset,proofData){const raw=JSON.stringify({asset:proofData(asset),proof:asset.proof});const bytes=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(raw));return approved.has([...new Uint8Array(bytes)].map(x=>x.toString(16).padStart(2,'0')).join(''))}
