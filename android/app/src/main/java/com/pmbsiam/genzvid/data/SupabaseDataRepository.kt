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
import java.util.UUID
import java.util.concurrent.TimeUnit

data class GzDocument(val id:String,val path:String,val data:JSONObject)

class SupabaseDataRepository(private val auth:SupabaseAuthRepository) {
    private val http=OkHttpClient.Builder().connectTimeout(15,TimeUnit.SECONDS).readTimeout(25,TimeUnit.SECONDS).build()
    private val jsonType="application/json; charset=utf-8".toMediaType()
    private fun id()=UUID.randomUUID().toString().replace("-","")
    private fun path(collection:String,doc:String)=collection.trim('/')+"/"+doc
    private suspend fun rpc(name:String,body:JSONObject):Any?=withContext(Dispatchers.IO){
        val session=auth.refreshSession()
        val request=Request.Builder().url(BuildConfig.SUPABASE_URL.trimEnd('/')+"/rest/v1/rpc/"+name)
            .header("apikey",BuildConfig.SUPABASE_PUBLISHABLE_KEY)
            .header("Authorization","Bearer "+(session?.accessToken?:BuildConfig.SUPABASE_PUBLISHABLE_KEY))
            .header("Content-Type","application/json")
            .post(body.toString().toRequestBody(jsonType)).build()
        http.newCall(request).execute().use { response ->
            val raw=response.body?.string().orEmpty()
            if(!response.isSuccessful) throw IOException(parseError(raw,response.code))
            when { raw.isBlank()->null; raw.startsWith("{")->JSONObject(raw); raw.startsWith("[")->JSONArray(raw); raw=="true"->true; raw=="false"->false; else->raw }
        }
    }
    private fun parseError(raw:String,code:Int):String=runCatching {
        val j=JSONObject(raw);j.optString("message").ifBlank{j.optString("msg")}.ifBlank{"Backend request failed ($code)."}
    }.getOrDefault("Backend request failed ($code).")
    private suspend fun get(path:String):JSONObject? {
        val result=rpc("gen_get",JSONObject().put("document_path",path)) as? JSONObject ?: return null
        return result.optJSONObject("data")
    }
    private suspend fun query(collection:String,constraints:JSONArray=JSONArray(),limit:Int=50):List<GzDocument>{
        val c=JSONArray().put(JSONObject().put("kind","limit").put("value",limit))
        for(i in 0 until constraints.length()) c.put(constraints.getJSONObject(i))
        val result=rpc("gen_query",JSONObject().put("collection_path",collection).put("constraints",c)) as? JSONArray ?: return emptyList()
        return (0 until result.length()).mapNotNull { i ->
            val item=result.optJSONObject(i)?:return@mapNotNull null
            val p=item.optString("path")
            val data=item.optJSONObject("data")?:JSONObject()
            GzDocument(p.substringAfterLast('/'),p,data)
        }
    }
    private suspend fun commit(operations:JSONArray):Any?=rpc("gen_commit",JSONObject().put("operations",operations))
    private fun op(path:String,kind:String,data:JSONObject?=null):JSONObject =
        JSONObject().put("path",path).put("op",kind).also { if(data!=null)it.put("data",data) }

    suspend fun createChannel(name:String,handle:String):String {
        val owner=auth.session?:throw IOException("Sign in first.")
        val cleanName=name.trim()
        if(cleanName.length<2||cleanName.length>60)throw IOException("Channel name must be 2–60 characters.")
        val cleanHandle=handle.trim().removePrefix("@").lowercase()
        if(!cleanHandle.matches(Regex("[a-z0-9_.]{3,30}")))throw IOException("Username must be 3–30 characters: letters, numbers, dot or underscore.")
        if(get(path("handles",cleanHandle))!=null)throw IOException("That username is already taken.")
        val channelId=id()
        val now=System.currentTimeMillis()
        val channel=JSONObject().put("owner_uid",owner.userId).put("name",cleanName).put("handle",cleanHandle)
            .put("description","").put("logo","").put("banner","").put("links",JSONArray())
            .put("layout",JSONArray().put("video").put("short").put("community").put("status"))
            .put("visibility","public").put("editors",JSONArray()).put("created",now)
        val ops=JSONArray().put(op(path("channels",channelId),"set",channel))
            .put(op(path("handles",cleanHandle),"set",JSONObject().put("channel_id",channelId).put("owner_uid",owner.userId)))
            .put(op(path("users",owner.userId),"merge",JSONObject().put("active_channel",channelId)))
        commit(ops);return channelId
    }
    suspend fun setProfileVisibility(channelId:String,visibility:String){
        if(visibility !in setOf("public","private"))throw IOException("Choose public or private profile visibility.")
        updateChannel(channelId,JSONObject().put("visibility",visibility))
    }
    suspend fun setProfileCustomization(channelId:String,theme:String,accent:String){
        if(theme !in setOf("dark","light","midnight","creator"))throw IOException("Unsupported profile theme.")
        if(!accent.matches(Regex("^#[0-9A-Fa-f]{6}$")))throw IOException("Enter a valid six-digit color.")
        updateChannel(channelId,JSONObject().put("profile_theme",theme).put("profile_accent",accent))
    }
    suspend fun pinPost(channelId:String,postId:String,pinned:Boolean){
        val post=get(path("content",postId))?:throw IOException("Post not found.")
        if(post.optString("channel_id")!=channelId||post.optString("owner_uid")!=auth.session?.userId)throw IOException("Only the post owner can pin it.")
        val channel=channel(channelId)
        val existing=channel.optJSONArray("pinned_posts")?:JSONArray()
        val values=(0 until existing.length()).map{existing.optString(it)}.toMutableList()
        if(pinned&&postId !in values)values.add(0,postId)
        if(!pinned)values.remove(postId)
        val array=JSONArray();values.take(3).forEach{array.put(it)}
        updateChannel(channelId,JSONObject().put("pinned_posts",array))
    }
    suspend fun setFeaturedMedia(channelId:String,postId:String?){
        if(postId!=null){
            val post=get(path("content",postId))?:throw IOException("Post not found.")
            if(post.optString("channel_id")!=channelId||post.optString("owner_uid")!=auth.session?.userId)throw IOException("Only your own media can be featured.")
        }
        updateChannel(channelId,JSONObject().put("featured_media",postId))
    }
    suspend fun profileStats(channelId:String):Map<String,Long>{
        suspend fun count(collection:String,constraints:JSONArray):Long{
            val result=rpc("gen_count",JSONObject().put("collection_path",collection).put("constraints",constraints))
            return when(result){is Number->result.toLong();is String->result.toLongOrNull()?:0L;else->0L}
        }
        fun where(field:String,value:String)=JSONArray().put(JSONObject().put("kind","where").put("field",field).put("op","==").put("value",value))
        val followers=count("links",where("target",channelId))
        val following=count("links",where("follower",channelId))
        val posts=count("content",where("channel_id",channelId))
        return mapOf("followers" to followers,"following" to following,"posts" to posts)
    }
    fun shareableProfileUrl(handle:String):String =
        "https://gen-z-vid-supabase.mirpurentertainmentn.chatgpt.site/@"+handle.trim().removePrefix("@")
    suspend fun setActiveChannel(channelId:String) {
        val owner=auth.session?:throw IOException("Sign in first.")
        val channel=channel(channelId)
        if(channel.optString("owner_uid")!=owner.userId)throw IOException("This channel is not owned by your account.")
        commit(JSONArray().put(op(path("users",owner.userId),"merge",JSONObject().put("active_channel",channelId))))
    }
    suspend fun myChannels():List<GzDocument>{
        val uid=auth.session?.userId?:throw IOException("Sign in first.")
        val owned=query("channels",JSONArray().put(JSONObject().put("kind","where").put("field","owner_uid").put("op","==").put("value",uid)),30)
        return owned
    }
    suspend fun channel(channelId:String)=get(path("channels",channelId))?:throw IOException("Channel not found.")
    suspend fun updateChannel(channelId:String,changes:JSONObject):JSONObject {
        val current=channel(channelId)
        if(current.optString("owner_uid")!=auth.session?.userId)throw IOException("Only the channel owner can edit this profile.")
        commit(JSONArray().put(op(path("channels",channelId),"merge",changes)))
        return channel(channelId)
    }
    suspend fun channelByHandle(handle:String):GzDocument? {
        val key=handle.trim().removePrefix("@").lowercase()
        val h=get(path("handles",key))?:return null
        val channelId=h.optString("channel_id")
        if(channelId.isBlank())return null
        return GzDocument(channelId,path("channels",channelId),channel(channelId))
    }
    suspend fun setHandle(channelId:String,handle:String){
        val clean=handle.trim().removePrefix("@").lowercase()
        if(!clean.matches(Regex("[a-z0-9_.]{3,30}")))throw IOException("Username must be 3–30 characters: letters, numbers, dot or underscore.")
        val owner=auth.session?.userId?:throw IOException("Sign in first.")
        val channel=channel(channelId)
        if(channel.optString("owner_uid")!=owner)throw IOException("Channel ownership required.")
        val existing=get(path("handles",clean))
        if(existing!=null&&existing.optString("channel_id")!=channelId)throw IOException("That username is already taken.")
        val old=channel.optString("handle")
        val ops=JSONArray().put(op(path("handles",clean),"set",JSONObject().put("channel_id",channelId).put("owner_uid",owner)))
            .put(op(path("channels",channelId),"merge",JSONObject().put("handle",clean)))
        if(old.isNotBlank()&&old!=clean)ops.put(op(path("handles",old),"delete"))
        commit(ops)
    }
    suspend fun follow(fromChannel:String,toChannel:String,enabled:Boolean,mode:String="all"){
        if(fromChannel==toChannel)throw IOException("You cannot follow your own channel.")
        val p=path("links",fromChannel+"__"+toChannel)
        if(enabled)commit(JSONArray().put(op(p,"set",JSONObject().put("follower",fromChannel).put("target",toChannel).put("mode",mode).put("created",System.currentTimeMillis()))))
        else commit(JSONArray().put(op(p,"delete")))
    }
    suspend fun following(channelId:String)=query("links",JSONArray().put(JSONObject().put("kind","where").put("field","follower").put("op","==").put("value",channelId)),100)
    suspend fun followers(channelId:String)=query("links",JSONArray().put(JSONObject().put("kind","where").put("field","target").put("op","==").put("value",channelId)),100)
    suspend fun isFollowing(from:String,to:String)=get(path("links",from+"__"+to))!=null

    suspend fun publicFeed():List<GzDocument>{
        val result=rpc("gen_public_feed_head",JSONObject().put("page_size",30)) as? JSONObject ?: return emptyList()
        val items=result.optJSONArray("items")?:return emptyList()
        return (0 until items.length()).mapNotNull { i ->
            val item=items.optJSONObject(i)?:return@mapNotNull null
            GzDocument(item.optString("id"),path("content",item.optString("id")),item.optJSONObject("data")?:JSONObject())
        }
    }
    suspend fun followingFeed(channelId:String):List<GzDocument>{
        val subscriptions=following(channelId)
        val targets=subscriptions.mapNotNull{it.data.optString("target").takeIf{s->s.isNotBlank()}}
        val all=mutableMapOf<String,GzDocument>()
        targets.forEach{target->runCatching{channelFeed(target)}.getOrDefault(emptyList()).forEach{all[it.id]=it}}
        return all.values.sortedByDescending{it.data.optLong("created")}
    }
    suspend fun homeFeed(channelId:String?,mode:String="for_you"):List<GzDocument>{
        val public=publicFeed()
        if(channelId.isNullOrBlank()||mode=="for_you")return public.sortedByDescending{it.data.optLong("created")}
        val followed=followingFeed(channelId)
        val merged=(public+followed).associateBy{it.id}.values
        return when(mode){"following"->followed;"latest"->merged.sortedByDescending{it.data.optLong("created")};else->public}
    }
    suspend fun channelFeed(channelId:String):List<GzDocument>{
        val entries=query(path("channels",channelId)+"/feed",limit=60)
        return entries.mapNotNull { entry ->
            val data=get(path("content",entry.id))?:return@mapNotNull null
            GzDocument(entry.id,path("content",entry.id),data)
        }.sortedByDescending { it.data.optLong("created") }
    }
    suspend fun publish(channelId:String,fields:JSONObject):String {
        val owner=auth.session?:throw IOException("Sign in to publish.")
        val channel=channel(channelId)
        if(channel.optString("owner_uid")!=owner.userId)throw IOException("Only the channel owner can publish from this channel.")
        val kind=fields.optString("kind","community")
        if(kind !in setOf("video","short","community","status"))throw IOException("Unsupported post type.")
        val visibility=fields.optString("visibility","public")
        if(visibility !in setOf("public","unlisted","friends","members","only_you","close_friends"))throw IOException("Choose a valid audience.")
        val title=fields.optString("title").trim()
        val description=fields.optString("description").trim()
        val media=fields.optString("media_url").trim()
        if(title.isBlank()&&description.isBlank()&&media.isBlank())throw IOException("Add text, a title or a media link.")
        if(media.isNotBlank()&&!media.startsWith("https://"))throw IOException("Media links must use HTTPS.")
        if(media.isNotBlank()&&visibility !in setOf("public","unlisted"))throw IOException("Media posts can only be Public or Unlisted.")
        if(visibility=="close_friends"&&(kind!="community"||media.isNotBlank()))throw IOException("Close-friends posts must be text-only community posts.")
        val postId=id();val now=System.currentTimeMillis()
        val post=JSONObject(fields.toString()).put("channel_id",channelId).put("channel_name",channel.optString("name"))
            .put("owner_uid",owner.userId).put("publish_at",now).put("created",now)
            .put("visibility",visibility).put("kind",kind)
            .put("expires",if(kind=="status")now+86_400_000L else 0L)
            .put("draft",false).put("chapter_search",true).put("remix_allowed",true)
        if(!post.has("poll"))post.put("poll",JSONArray())
        if(!post.has("poll_closed"))post.put("poll_closed",false)
        if(!post.has("category"))post.put("category","other")
        val ops=JSONArray().put(op(path("content",postId),"set",post))
            .put(op(path("channels",channelId)+"/feed/"+postId,"set",JSONObject().put("channel_id",channelId).put("kind",kind).put("created",now)))
        if(visibility=="public")ops.put(op(path("catalog",postId),"set",JSONObject().put("channel_id",channelId).put("kind",kind).put("listed_at",now)))
        commit(ops);return postId
    }
    suspend fun editPost(postId:String,changes:JSONObject){
        val post=get(path("content",postId))?:throw IOException("Post not found.")
        if(post.optString("owner_uid")!=auth.session?.userId)throw IOException("Only the post owner can edit it.")
        val safe=JSONObject(changes.toString()).put("updated",System.currentTimeMillis())
        commit(JSONArray().put(op(path("content",postId),"merge",safe)))
    }
    suspend fun deletePost(postId:String){
        val post=get(path("content",postId))?:return
        if(post.optString("owner_uid")!=auth.session?.userId)throw IOException("Only the post owner can delete it.")
        val channel=post.optString("channel_id")
        commit(JSONArray().put(op(path("content",postId),"delete"))
            .put(op(path("catalog",postId),"delete"))
            .put(op(path("channels",channel)+"/feed/"+postId,"delete")))
    }
    suspend fun react(postId:String,channelId:String,value:Int){
        if(value !in -1..1||value==0)throw IOException("Invalid reaction.")
        commit(JSONArray().put(op(path("content",postId)+"/reactions/"+channelId,"set",JSONObject().put("value",value))))
    }
    suspend fun comments(postId:String)=query(path("content",postId)+"/comments",limit=100).sortedBy { it.data.optLong("created") }
    suspend fun addComment(postId:String,channelId:String,channelName:String,text:String,parentId:String=""):String {
        val owner=auth.session?:throw IOException("Sign in to comment.")
        val clean=text.trim();if(clean.isBlank()||clean.length>3000)throw IOException("Comment must be 1–3000 characters.")
        val commentId=id();val data=JSONObject().put("text",clean).put("parent",parentId).put("channel_id",channelId)
            .put("name",channelName).put("owner_uid",owner.userId).put("created",System.currentTimeMillis())
        commit(JSONArray().put(op(path("content",postId)+"/comments/"+commentId,"set",data)));return commentId
    }
    suspend fun deleteComment(postId:String,commentId:String){
        val p=path("content",postId)+"/comments/"+commentId
        val c=get(p)?:return
        if(c.optString("owner_uid")!=auth.session?.userId)throw IOException("Only your own comment can be deleted.")
        commit(JSONArray().put(op(p,"delete")))
    }
    suspend fun vote(postId:String,channelId:String,choice:Int){
        commit(JSONArray().put(op(path("content",postId)+"/votes/"+channelId,"set",JSONObject().put("choice",choice))))
    }
    suspend fun saveToLibrary(channelId:String,postId:String,later:Boolean=true){
        val uid=auth.session?.userId?:throw IOException("Sign in to save posts.")
        commit(JSONArray().put(op(path("users",uid)+"/library/"+channelId+"__"+postId,"merge",
            JSONObject().put("channel_id",channelId).put("content_id",postId).put("later",later).put("updated",System.currentTimeMillis()))))
    }
    suspend fun history(channelId:String,postId:String){
        val uid=auth.session?.userId?:return
        commit(JSONArray().put(op(path("users",uid)+"/library/"+channelId+"__"+postId,"merge",
            JSONObject().put("channel_id",channelId).put("content_id",postId).put("history",true).put("updated",System.currentTimeMillis()))))
    }
    suspend fun drafts(channelId:String)=query("users/"+(auth.session?.userId?:throw IOException("Sign in first."))+"/drafts",limit=100)
    suspend fun saveDraft(channelId:String,fields:JSONObject,draftId:String=id()):String {
        val uid=auth.session?.userId?:throw IOException("Sign in to save drafts.")
        commit(JSONArray().put(op(path("users",uid)+"/drafts/"+draftId,"merge",
            JSONObject(fields.toString()).put("channel_id",channelId).put("updated",System.currentTimeMillis()))))
        return draftId
    }
    suspend fun deleteDraft(draftId:String){
        val uid=auth.session?.userId?:throw IOException("Sign in first.")
        commit(JSONArray().put(op(path("users",uid)+"/drafts/"+draftId,"delete")))
    }
}
