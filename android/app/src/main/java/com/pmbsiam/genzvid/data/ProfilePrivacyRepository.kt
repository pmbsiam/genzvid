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
import java.net.URLEncoder
import java.util.concurrent.TimeUnit

data class BirthdayPrivacy(val month:Int,val day:Int,val visibility:String)
data class RelationshipPrivacy(val status:String,val visibility:String)

class ProfilePrivacyRepository(private val auth:SupabaseAuthRepository){
 private val http=OkHttpClient.Builder().connectTimeout(15,TimeUnit.SECONDS).readTimeout(20,TimeUnit.SECONDS).build()
 private val json="application/json; charset=utf-8".toMediaType()
 private fun enc(s:String)=URLEncoder.encode(s,"UTF-8")
 private fun request(path:String,method:String="GET",body:JSONObject?=null):String {
  val s=auth.session?:throw IOException("Sign in first.")
  val b=Request.Builder().url(BuildConfig.SUPABASE_URL.trimEnd('/')+"/rest/v1/"+path)
   .header("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY).header("Authorization","Bearer "+s.accessToken)
   .header("Content-Type","application/json").header("Prefer","return=representation")
  when(method){"POST"->b.post((body?:JSONObject()).toString().toRequestBody(json));"PATCH"->b.patch((body?:JSONObject()).toString().toRequestBody(json));"DELETE"->b.delete()}
  http.newCall(b.build()).execute().use{r->val raw=r.body?.string().orEmpty();if(!r.isSuccessful)throw IOException("Profile privacy request failed ("+r.code+"): "+raw.take(240));return raw}
 }
 suspend fun load(channelId:String):Pair<BirthdayPrivacy?,RelationshipPrivacy?> = withContext(Dispatchers.IO){
  val birth=request("genzvid_profile_birthdays?channel_id=eq."+enc(channelId)+"&select=birth_month,birth_day,visibility")
  val rel=request("genzvid_profile_relationships?channel_id=eq."+enc(channelId)+"&select=relationship_status,visibility")
  val b=runCatching{JSONArray(birth).optJSONObject(0)}.getOrNull()
  val r=runCatching{JSONArray(rel).optJSONObject(0)}.getOrNull()
  Pair(b?.let{BirthdayPrivacy(it.optInt("birth_month"),it.optInt("birth_day"),it.optString("visibility"))},r?.let{RelationshipPrivacy(it.optString("relationship_status"),it.optString("visibility"))})
 }
 suspend fun saveBirthday(channelId:String,month:Int,day:Int,visibility:String)=withContext(Dispatchers.IO){
  val days=when(month){2->29;4,6,9,11->30;else->31}
  if(month !in 1..12||day !in 1..days)throw IOException("Enter a valid month and day.")
  if(visibility !in setOf("private","channel_viewers"))throw IOException("Invalid birthday visibility.")
  val s=auth.session?:throw IOException("Sign in first.")
  val body=JSONObject().put("owner_uid",s.userId).put("channel_id",channelId).put("birth_month",month).put("birth_day",day).put("visibility",visibility)
  val filter="genzvid_profile_birthdays?channel_id=eq."+enc(channelId)
  val patch=JSONObject().put("birth_month",month).put("birth_day",day).put("visibility",visibility)
  val patched=request(filter,"PATCH",patch)
  if(patched=="[]"||patched.isBlank())request("genzvid_profile_birthdays","POST",body)
 }
 suspend fun saveRelationship(channelId:String,status:String,visibility:String)=withContext(Dispatchers.IO){
  if(status !in setOf("single","in_relationship","married","complicated"))throw IOException("Choose a valid relationship status.")
  if(visibility !in setOf("private","channel_viewers"))throw IOException("Invalid relationship visibility.")
  val s=auth.session?:throw IOException("Sign in first.")
  val body=JSONObject().put("owner_uid",s.userId).put("channel_id",channelId).put("relationship_status",status).put("visibility",visibility)
  val patch=JSONObject().put("relationship_status",status).put("visibility",visibility)
  val patched=request("genzvid_profile_relationships?channel_id=eq."+enc(channelId),"PATCH",patch)
  if(patched=="[]"||patched.isBlank())request("genzvid_profile_relationships","POST",body)
 }
 suspend fun closeFriends(channelId:String):List<String> = withContext(Dispatchers.IO){
  val raw=request("genzvid_close_friends?owner_channel_id=eq."+enc(channelId)+"&select=friend_channel_id")
  val a=JSONArray(raw);(0 until a.length()).mapNotNull{a.optJSONObject(it)?.optString("friend_channel_id")}
 }
 suspend fun addCloseFriend(channelId:String,friendChannelId:String)=withContext(Dispatchers.IO){
  if(channelId==friendChannelId)throw IOException("You cannot add your own channel.")
  request("genzvid_close_friends","POST",JSONObject().put("owner_channel_id",channelId).put("friend_channel_id",friendChannelId))
 }
 suspend fun removeCloseFriend(channelId:String,friendChannelId:String)=withContext(Dispatchers.IO){
  request("genzvid_close_friends?owner_channel_id=eq."+enc(channelId)+"&friend_channel_id=eq."+enc(friendChannelId),"DELETE")
 }
}
