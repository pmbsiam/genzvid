# Fresh Rise distribution

Public video and Shorts feeds use content-level ranking without subscriber totals or channel reputation. Each ten slots contain seven preference slots and three exploration slots. Title/tag keyword overlap and category affinity contribute to preferences. Unseen eligible content remains available even with weak engagement.

The initial target is 100 unique signed-in accounts per video, excluding its owner. Exposure requires an issued offer and a viewport dwell acknowledgment after at least one second. Available traffic and viewers continuing to browse determine delivery: this is a scheduling target, not a promise of 100 people or a traffic deadline. Anonymous browsing works but does not count toward unique-account targets. Multiple accounts are not necessarily distinct humans.

Quality combines bounded watch-duration ratio (54%), like ratio (22.5%), share intent ratio (13.5%) and completion ratio (10%). After 100 unique exposures, quality >=0.35 opens the 500 target; after 500, quality >=0.45 opens 5,000. Unknown durations do not receive fabricated retention credit. Skips never disqualify a video.

Age penalty is ln(1+ageDays)/(1+8*quality). Every 15 minutes, a server Cron job selects up to 64 random public videos older than 14 days with fewer than ten measured recent exposures and either >=35% measured retention over at least five exposures or existing historical watch time. The history is only a sampling signal; historical impressions are never invented.

Viewer receipts prevent immediate repeats. Unviewed offers can retry after two hours; liked or substantially watched items can resurface after seven days. Existing local playback resume remains in place. A bounded catalog fallback preserves browsing if the RPC fails.

Tables have RLS and no direct client access. RPCs enforce public visibility, authenticated event ownership, elapsed-time watch caps and one lifetime exposure per account/video. Telemetry is client-reported and is not fraud-proof. Share metrics represent share intent, not proof of delivery. Watch events flush in 15-second batches; closing the app may lose the final unflushed seconds. At 440 MiB database size, new offer storage pauses while feed reads continue. Cron deletes expired unviewed offers but retains measured unique-account receipts.

Creator Studio shows pending baseline and scaling targets. Existing historic analytics remain separate from newly measured distribution telemetry. Browser/device verification was unavailable in the managed build environment; SQL security, feed behavior, client isolation and app integration were tested automatically.
