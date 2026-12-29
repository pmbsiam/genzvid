package com.pmbsiam.genzvid.data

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

data class AuthSession(val accessToken:String,val refreshToken:String,val userId:String,val email:String?)
class SupabaseAuthRepository {
 private val http=OkHttpClient.Builder().connectTimeout(15,TimeUnit.SECONDS).readTimeout(20,TimeUnit.SECONDS).build()
 private val jsonType="application/json; charset=utf-8".toMediaType()
 @Volatile var session:AuthSession?=null
  private set
 suspend fun signIn(email:String,password:String)=store(request("/auth/v1/token?grant_type=password",JSONObject().put("email",email.trim()).put("password",password)))
 suspend fun signUp(email:String,password:String,name:String):AuthSession? {
  val data=request("/auth/v1/signup",JSONObject().put("email",email.trim()).put("password",password).put("data",JSONObject().put("full_name",name.trim())))
  return if(data.optString("access_token").isBlank()) null else store(data)
 }
 suspend fun magicLink(email:String){request("/auth/v1/otp",JSONObject().put("email",email.trim()).put("create_user",false))}
 suspend fun resetPassword(email:String){request("/auth/v1/recover",JSONObject().put("email",email.trim()))}
 suspend fun signOut(){val s=session?:return;request("/auth/v1/logout",JSONObject(),s.accessToken);session=null}
 fun acceptOAuthCallback(uri:String):AuthSession? {
  val fields=uri.substringAfter("#","").split("&").mapNotNull { p->val a=p.split("=",limit=2);if(a.size==2)a[0] to java.net.URLDecoder.decode(a[1],"UTF-8") else null}.toMap()
  val token=fields["access_token"]?:return null
  val payload=token.split(".").getOrNull(1)?:return null
  val claims=runCatching { JSONObject(String(java.util.Base64.getUrlDecoder().decode(payload), Charsets.UTF_8)) }.getOrNull()?:return null
  val uid=claims.optString("sub").takeIf{it.isNotBlank()}?:return null
  val email=fields["email"]?:claims.optString("email").takeIf{it.isNotBlank()}
  return AuthSession(token,fields["refresh_token"].orEmpty(),uid,email).also{session=it}
 }
 private fun store(j:JSONObject):AuthSession {
  val user=j.optJSONObject("user")?:throw IOException("Authentication response was incomplete.")
  val token=j.optString("access_token")
  if(token.isBlank())throw IOException("No access token returned.")
  return AuthSession(token,j.optString("refresh_token"),user.optString("id"),user.optString("email").takeIf{it.isNotBlank()}).also{session=it}
 }
 private suspend fun request(path:String,body:JSONObject,bearer:String?=null):JSONObject=withContext(Dispatchers.IO){
  val b=Request.Builder().url(BuildConfig.SUPABASE_URL.trimEnd('/')+path).header("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY).header("Content-Type","application/json").post(body.toString().toRequestBody(jsonType))
  if(bearer!=null)b.header("Authorization","Bearer $bearer")
  http.newCall(b.build()).execute().use{r->
   val raw=r.body?.string().orEmpty()
   if(!r.isSuccessful){val msg=runCatching{JSONObject(raw).optString("msg").ifBlank{JSONObject(raw).optString("message")}}.getOrNull();throw IOException(msg?.takeIf{it.isNotBlank()}?:"Request failed (${r.code}).")}
   if(raw.isBlank())JSONObject() else JSONObject(raw)
  }
 }
}
