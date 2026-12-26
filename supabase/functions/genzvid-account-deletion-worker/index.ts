import "jsr:@supabase/functions-js/edge-runtime.d.ts";
Deno.serve(() => Response.json({ ready: false, message: "Worker implementation pending" }, { status: 503 }));
