package com.pmbsiam.genzvid.data

import android.content.Context
import com.pmbsiam.genzvid.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

data class AuthSession(val accessToken:String,val refreshToken:String,val userId:String,val email:String?,val expiresAt:Long=0L)

class SupabaseAuthRepository(context:Context) {
 private val vault=AuthSessionStore(context)
 private val http=OkHttpClient.Builder().connectTimeout(15,TimeUnit.SECONDS).readTimeout(20,TimeUnit.SECONDS).build()
 private val jsonType="application/json; charset=utf-8".toMediaType()
 @Volatile var session:AuthSession?=vault.load()
  private set

 suspend fun signIn(email:String,password:String)=store(request("/auth/v1/token?grant_type=password",JSONObject().put("email",email.trim()).put("password",password)))
 suspend fun signUp(email:String,password:String,name:String):AuthSession? {
  val data=request("/auth/v1/signup",JSONObject().put("email",email.trim()).put("password",password).put("data",JSONObject().put("full_name",name.trim())))
  return if(data.optString("access_token").isBlank()) null else store(data)
 }
 suspend fun magicLink(email:String){request("/auth/v1/otp",JSONObject().put("email",email.trim()).put("create_user",false))}
 suspend fun resetPassword(email:String){request("/auth/v1/recover",JSONObject().put("email",email.trim()))}
 suspend fun requestPhoneOtp(phone:String){request("/auth/v1/otp",JSONObject().put("phone",phone.trim()).put("channel","sms"))}
 suspend fun verifyEmailOtp(email:String,token:String){val result=request("/auth/v1/verify",JSONObject().put("type","email").put("email",email.trim()).put("token",token.trim()));if(result.has("access_token"))store(result)}
 suspend fun signOut(){val s=session;if(s!=null)request("/auth/v1/logout",JSONObject(),s.accessToken);session=null;vault.clear()}
 suspend fun refreshSession():AuthSession? {
  val current=session?:return null
  if(current.expiresAt==0L||current.expiresAt>System.currentTimeMillis()/1000+60)return current
  if(current.refreshToken.isBlank()){session=null;vault.clear();return null}
  return store(request("/auth/v1/token?grant_type=refresh_token",JSONObject().put("refresh_token",current.refreshToken)))
 }
 suspend fun changePassword(newPassword:String){
  if(newPassword.length<8)throw IOException("Use at least 8 characters for your new password.")
  val current=refreshSession()?:throw IOException("Sign in again to change your password.")
  withContext(Dispatchers.IO){
   val request=Request.Builder().url(BuildConfig.SUPABASE_URL.trimEnd('/')+"/auth/v1/user")
    .header("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY).header("Authorization","Bearer "+current.accessToken)
    .header("Content-Type","application/json").put(JSONObject().put("password",newPassword).toString().toRequestBody(jsonType)).build()
   http.newCall(request).execute().use{response->if(!response.isSuccessful)throw IOException("Password update failed ("+response.code+").")}
  }
 }
 fun acceptOAuthCallback(uri:String):AuthSession? {
  val raw=uri.substringAfter("#",uri.substringAfter("?", ""))
  val fields=raw.split("&").mapNotNull{p->val a=p.split("=",limit=2);if(a.size==2)a[0] to java.net.URLDecoder.decode(a[1],"UTF-8") else null}.toMap()
  val token=fields["access_token"]?:return null
  val payload=token.split(".").getOrNull(1)?:return null
  val claims=runCatching{JSONObject(String(java.util.Base64.getUrlDecoder().decode(payload),Charsets.UTF_8))}.getOrNull()?:return null
  val uid=claims.optString("sub").takeIf{it.isNotBlank()}?:return null
  val email=fields["email"]?:claims.optString("email").takeIf{it.isNotBlank()}
  val expiry=System.currentTimeMillis()/1000+(fields["expires_in"]?.toLongOrNull()?:3600L)
  return AuthSession(token,fields["refresh_token"].orEmpty(),uid,email,expiry).also{session=it;vault.save(it)}
 }
 fun acceptSessionResponse(json:JSONObject):AuthSession? {
  if(json.optString("access_token").isBlank())return null
  return store(json)
 }
 private fun store(json:JSONObject):AuthSession {
  val user=json.optJSONObject("user")?:throw IOException("Authentication response was incomplete.")
  val token=json.optString("access_token")
  if(token.isBlank())throw IOException("No access token returned.")
  val expiry=json.optLong("expires_at",System.currentTimeMillis()/1000+json.optLong("expires_in",3600))
  return AuthSession(token,json.optString("refresh_token"),user.optString("id"),user.optString("email").takeIf{it.isNotBlank()},expiry).also{session=it;vault.save(it)}
 }
 private suspend fun request(path:String,body:JSONObject,bearer:String?=null):JSONObject=withContext(Dispatchers.IO){
  val builder=Request.Builder().url(BuildConfig.SUPABASE_URL.trimEnd('/')+path)
   .header("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY).header("Content-Type","application/json")
   .post(body.toString().toRequestBody(jsonType))
  if(bearer!=null)builder.header("Authorization","Bearer "+bearer)
  http.newCall(builder.build()).execute().use{response->
   val raw=response.body?.string().orEmpty()
   if(!response.isSuccessful){val message=runCatching{JSONObject(raw).optString("msg").ifBlank{JSONObject(raw).optString("message")}}.getOrNull();throw IOException(message?.takeIf{it.isNotBlank()}?:"Request failed ("+response.code+").")}
   if(raw.isBlank())JSONObject()else JSONObject(raw)
  }
 }
}
