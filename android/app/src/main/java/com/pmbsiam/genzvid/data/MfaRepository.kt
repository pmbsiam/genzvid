package com.pmbsiam.genzvid.data

import com.pmbsiam.genzvid.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.concurrent.TimeUnit

data class MfaFactor(val id:String,val friendlyName:String,val status:String,val factorType:String)
data class TotpEnrollment(val factorId:String,val qrCode:String,val secret:String,val uri:String)

class MfaRepository(private val auth:SupabaseAuthRepository){
 private val http=OkHttpClient.Builder().connectTimeout(15,TimeUnit.SECONDS).readTimeout(20,TimeUnit.SECONDS).build()
 private val media="application/json; charset=utf-8".toMediaType()
 private fun request(path:String,method:String="GET",body:JSONObject?=null):JSONObject=runBlockingRequest(path,method,body)
 private fun runBlockingRequest(path:String,method:String,body:JSONObject?):JSONObject {
  val session=auth.session?:throw IOException("Sign in first.")
  val builder=Request.Builder().url(BuildConfig.SUPABASE_URL.trimEnd('/')+path)
   .header("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY).header("Authorization","Bearer "+session.accessToken)
   .header("Content-Type","application/json")
  when(method){"POST"->builder.post((body?:JSONObject()).toString().toRequestBody(media));"DELETE"->builder.delete((body?.toString()?.toRequestBody(media)))}
  http.newCall(builder.build()).execute().use{r->val raw=r.body?.string().orEmpty();if(!r.isSuccessful)throw IOException("MFA request failed ("+r.code+"): "+raw.take(300));return if(raw.isBlank())JSONObject()else JSONObject(raw)}
 }
 suspend fun factors():List<MfaFactor> =withContext(Dispatchers.IO){
  val j=request("/auth/v1/factors")
  val arr=j.optJSONArray("all")?:j.optJSONArray("factors")?:JSONArray()
  (0 until arr.length()).mapNotNull{i->arr.optJSONObject(i)?.let{MfaFactor(it.optString("id"),it.optString("friendly_name"),it.optString("status"),it.optString("factor_type"))}}
 }
 suspend fun enrollTotp(label:String="GEN Z VID Android"):TotpEnrollment=withContext(Dispatchers.IO){
  val j=request("/auth/v1/factors","POST",JSONObject().put("factor_type","totp").put("friendly_name",label))
  val totp=j.optJSONObject("totp")?:throw IOException("Supabase did not return TOTP setup data.")
  TotpEnrollment(j.optString("id"),totp.optString("qr_code"),totp.optString("secret"),totp.optString("uri"))
 }
 suspend fun challenge(factorId:String):String=withContext(Dispatchers.IO){
  request("/auth/v1/factors/"+factorId+"/challenge","POST",JSONObject()).optString("id").takeIf{it.isNotBlank()}?:throw IOException("MFA challenge was not created.")
 }
 suspend fun verify(factorId:String,challengeId:String,code:String):JSONObject=withContext(Dispatchers.IO){
  if(!code.matches(Regex("[0-9]{6}")))throw IOException("Enter the six-digit authenticator code.")
  val verified=request("/auth/v1/factors/"+factorId+"/verify","POST",JSONObject().put("challenge_id",challengeId).put("code",code))
  auth.acceptSessionResponse(verified)
  verified
 }
 suspend fun unenroll(factorId:String)=withContext(Dispatchers.IO){request("/auth/v1/factors/"+factorId,"DELETE")}
 suspend fun generateRecoveryCodes():List<String> =withContext(Dispatchers.IO){
  val session=auth.session?:throw IOException("Sign in first.")
  val random=SecureRandom()
  val codes=(1..10).map{val bytes=ByteArray(16);random.nextBytes(bytes);bytes.joinToString(""){"%02x".format(it)}.chunked(4).joinToString("-")}
  val hashes=JSONArray()
  codes.forEach{code->hashes.put(MessageDigest.getInstance("SHA-256").digest(code.replace("-","").toByteArray()).joinToString(""){"%02x".format(it)})}
  val body=JSONObject().put("p_hashes",hashes)
  withContext(Dispatchers.IO){
   val b=Request.Builder().url(BuildConfig.SUPABASE_URL.trimEnd('/')+"/rest/v1/rpc/genzvid_replace_recovery_codes")
    .header("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY).header("Authorization","Bearer "+session.accessToken)
    .header("Content-Type","application/json").post(body.toString().toRequestBody(media)).build()
   http.newCall(b).execute().use{r->if(!r.isSuccessful)throw IOException("Recovery-code replacement failed ("+r.code+").")}
  }
  codes
 }
 suspend fun consumeRecoveryCode(code:String):Boolean=withContext(Dispatchers.IO){
  val session=auth.session?:throw IOException("Sign in first.")
  val normalized=code.replace("-","").trim().lowercase()
  val hash=MessageDigest.getInstance("SHA-256").digest(normalized.toByteArray()).joinToString(""){"%02x".format(it)}
  val body=JSONObject().put("p_code_hash",hash)
  val b=Request.Builder().url(BuildConfig.SUPABASE_URL.trimEnd('/')+"/rest/v1/rpc/genzvid_consume_recovery_code")
   .header("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY).header("Authorization","Bearer "+session.accessToken)
   .header("Content-Type","application/json").post(body.toString().toRequestBody(media)).build()
  http.newCall(b).execute().use{r->if(!r.isSuccessful)throw IOException("Recovery code could not be checked.");r.body?.string()?.trim()=="true"}
 }
}
