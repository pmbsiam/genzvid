# Call session recovery

Evidence: production gen-media/token logs had both 401 and 403 after calls were accepted. Recent call ownership fields matched current owners. No permissions were relaxed.

Changes:
- Firebase-compatible auth-state listeners notify on identity changes, not same-user Supabase token refresh/SIGNED_IN events. This prevents channel/page/call reinitialization on session renewal.
- getIdToken(force) refreshes near expiry and coalesces concurrent refreshes, with identity checks before and after refresh.
- Call/media POST requests retry exactly once after 401 with forced refresh. 403 does not bypass authorization or loop.
- Backend authentication outages return 503 rather than the misleading Sign in again/401. Expiry during a subsequent authorized document read remains 401.
- Incoming signals are watched for all channels owned by the signed-in account, not only the currently selected channel. Failed fetches are not permanently marked seen.
- Receiver camera/microphone denial/missing/busy device errors keep the ringing call available for retry until its normal timeout; no browser/OS permission is bypassed.
- Multiple receiver devices dismiss the losing incoming UI when another device answers, without ending that accepted call. Publication errors are awaited.

Existing mutual membership, owner, active-call and short-lived room/stream token checks are retained. No content, chat messages, Supabase schema or RLS changes are made.

Automated tests cover two-user call signaling/accept/end/unlock, unrelated-user denial, same-user refresh stability, retry bounds, backend expiry/outage classification and existing OAuth/app flow. Live health/invalid-session checks can verify deployed HTTP behavior. Actual two-device microphone/video transport remains a real-device verification requirement; no real call is placed as part of these tests. Closed app/background incoming push and native wrapper permission handling are not implemented by this change.
