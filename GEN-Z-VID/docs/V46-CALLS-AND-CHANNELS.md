# v46 — Create Live, channel discovery and call controls

## Where to find the changes (mobile and desktop)

- Animated Plus → Go Live → Video Live or Podcast Live (Audio Only) → Camera / microphone. Select Streaming software when its service status is ready.
- Channel Home now preserves the configured sections instead of replacing them with a flat paginated video grid. Configured Featured Channels appear on Home, including channels whose older section list lacks the new section key. The Featured Channels tab lists configured channels separately. Videos and other catalog tabs retain pagination. Ownership, source visibility, handles and audience rules still apply.
- Channel Home and Live tab show currently active public live sessions with channel image/name and Watch live or Listen live entry points. A refresh control updates the listing. No private account email is exposed.
- Library tools, channel controls, action rails and call toolbars keep labels in one line and scroll horizontally. Animated Plus and logo behavior are retained.
- Personal calls: Minimize/Expand preserves the exact media nodes. Share screen replaces the camera track and Stop sharing restores it. Switch camera chooses the next available camera. Add people opens the mutual-channel picker, creates an authorized ad hoc group and rings invited people after consent. The original call ends only after group creation succeeds.
- Group/live calls: Share screen, Minimize/Expand, Copy invite link and Add people join existing mic/camera/speaker/co-host controls. Group calls remain six equal publishers. Invitations require mutual channels; existing chat groups also require group membership. Live invitations do not automatically grant publishing: host promotion is still required.
- End removes the personal call interface and closes local media immediately before waiting on persistence or SDK leave. Stalled SDK teardown is bounded. Room Leave also dismisses the UI before network teardown. Back minimizes an active call while normal page navigation continues. A second navigation does not expand it again.

## Stream key setup and limits

Server Secrets: AGORA_CUSTOMER_ID, AGORA_CUSTOMER_SECRET, AGORA_MEDIA_GATEWAY_REGION (ap/na/eu/cn), AGORA_RTMP_SERVER (the actual RTMP server URL from the provider, ending /live). The existing App ID, Certificate and publishing-privilege authentication must also be ready. Enable Agora Media Gateway in the provider console. REST credentials never enter client code. No fake stream key is created when configuration is absent.

A live host can request a private one-hour stream key bound to a separate encoder UID; it is different from the browser host UID. Keys are stored only in a private RLS-protected table and are disclosed only after host ownership and current session checks. Creation leases prevent concurrent issuance. End first revokes the key and uses Agora online-stream SID disconnection to stop an active matching encoder; deleting the key alone would not stop an already connected stream. Stream key generation uses the official Media Gateway REST API. The controller window must remain open for host heartbeat/discovery. Closing a browser cannot guarantee a remote encoder has stopped; stop it before closing.

Provider references: https://docs.agora.io/en/api-reference/api-ref/rtmp-gateway/create-streaming-key ; https://docs.agora.io/en/api-reference/api-ref/rtmp-gateway/delete-streaming-key ; https://docs.agora.io/en/api-reference/api-ref/rtmp-gateway/query-streaming-list ; https://docs.agora.io/en/api-reference/api-ref/rtmp-gateway/force-disconnection

## Verification

22 automated suites passed, including real PostgreSQL authorization functions with eight fixture accounts; mutual-only ad hoc invitations and six-person cap; host/session-bound stream-key leases and idempotent reuse; simulated provider revocation plus actual matching SID disconnection; public discovery excluding keys/emails; SDK-backed UI stubs for screen start/stop, camera switching, role renewal and minimize/expand; full app/adapter/database Featured Channels Home and tab rendering; retained eleven Create entries (the ten existing actions plus Go Live); call End against indefinitely stalled SDK leave; existing uploads, player, legal routes, locale, settings, search, reports, support/events and updates.

These tests use simulated external Agora/Telegram transports. Live camera/audio delivery, OBS streaming and phone-specific screen capture require external acceptance; supported desktop screen capture is implemented, but browsers without getDisplayMedia show an honest unsupported message. Native background/lock-screen calls cannot be guaranteed by a PWA. No recording, transcoding or payment provider has been enabled. Managed preview failed because the preview daemon mailbox is unavailable; no physical mobile/desktop visual acceptance is claimed.

Production readiness check after deployment: gen-agora health returned HTTP 200, configured=true, liveAvailable=true, streamKeyAvailable=false. Public live-feed returned HTTP 200 with an empty list. SQL checks confirmed anon/authenticated cannot invoke private encoder issuance directly and service_role can invoke the authorized gateway RPC. No actual account key was printed.
