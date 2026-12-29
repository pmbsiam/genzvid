package com.pmbsiam.genzvid
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.pmbsiam.genzvid.data.*
import kotlinx.coroutines.launch
import org.json.JSONObject

private val BG=Color(0xFF080B14); private val SURFACE=Color(0xFF171D2D); private val ACCENT=Color(0xFF48E2C4); private val PURPLE=Color(0xFF9B78FF)
class MainActivity:ComponentActivity(){
 private val auth by lazy{SupabaseAuthRepository(applicationContext)}
 private var authCallback:(()->Unit)?=null
 private fun openGoogle(){startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(BuildConfig.SUPABASE_URL+"/auth/v1/authorize?provider=google&redirect_to=genzvid://auth")))}
 override fun onCreate(savedInstanceState:Bundle?){super.onCreate(savedInstanceState);intent?.data?.let{auth.acceptOAuthCallback(it.toString())};setContent{App(auth,{openGoogle()}){callback->authCallback=callback}}}
 override fun onNewIntent(i:Intent){super.onNewIntent(i);setIntent(i);i.data?.let{auth.acceptOAuthCallback(it.toString());authCallback?.invoke()}}
}
@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun App(auth:SupabaseAuthRepository,google:()->Unit,registerAuthCallback:((()->Unit)->Unit)){
 val context=LocalContext.current;val repo= remember{SupabaseDataRepository(auth)};val mfa=remember{MfaRepository(auth)};val privacy=remember{ProfilePrivacyRepository(auth)};val scope=rememberCoroutineScope();val snack=remember{SnackbarHostState()}
 var tab by remember{mutableStateOf("Home")};var signed by remember{mutableStateOf(auth.session!=null)};var authDialog by remember{mutableStateOf(false)}
 var createChannel by remember{mutableStateOf(false)};var edit by remember{mutableStateOf(false)};var publish by remember{mutableStateOf(false)};var securityOpen by remember{mutableStateOf(false)};var privacyOpen by remember{mutableStateOf(false)};var closeFriendsOpen by remember{mutableStateOf(false)}
 var channelId by remember{mutableStateOf<String?>(null)};var channelName by remember{mutableStateOf("")};var handle by remember{mutableStateOf("")}
 var channels by remember{mutableStateOf(emptyList<GzDocument>())};var feed by remember{mutableStateOf(emptyList<GzDocument>())};var stats by remember{mutableStateOf(emptyMap<String,Long>())};var following by remember{mutableStateOf(emptyList<GzDocument>())}
 SideEffect{registerAuthCallback{signed=true;authDialog=false;tab="You"}}
 var query by remember{mutableStateOf("")};var feedMode by remember{mutableStateOf("for_you")};var selected by remember{mutableStateOf<GzDocument?>(null)};var comment by remember{mutableStateOf("")};var postComments by remember{mutableStateOf(emptyList<GzDocument>())};var notice by remember{mutableStateOf<String?>(null)};var busy by remember{mutableStateOf(false)}
 suspend fun loadChannels(){if(!signed)return;runCatching{repo.myChannels()}.onSuccess{channels=it;if(channelId==null&&it.isNotEmpty()){channelId=it[0].id;channelName=it[0].data.optString("name");handle=it[0].data.optString("handle")}}.onFailure{notice=it.message}}
 suspend fun loadFeed(){busy=true;runCatching{repo.homeFeed(channelId,feedMode)}.onSuccess{feed=it}.onFailure{notice=it.message};busy=false}
 LaunchedEffect(signed){if(signed){loadChannels();loadFeed()}else{channelId=null;channels=emptyList();feed=emptyList()}}
 LaunchedEffect(channelId,feedMode){if(signed){loadFeed();channelId?.let{id->runCatching{repo.profileStats(id)}.onSuccess{stats=it}.onFailure{notice=it.message}}}}
 LaunchedEffect(notice){notice?.let{snack.showSnackbar(it);notice=null}}
 MaterialTheme(colorScheme=darkColorScheme(primary=PURPLE,secondary=ACCENT,background=BG,surface=SURFACE)){
 Scaffold(
  containerColor=BG,
  snackbarHost={SnackbarHost(snack)},
  topBar={
   CenterAlignedTopAppBar(
    title={Text("GEN Z VID",fontWeight=FontWeight.Black,color=Color.White)},
    actions={
     IconButton(onClick={tab="Discover"}){Icon(Icons.Default.Search,null)}
     IconButton(onClick={if(signed)tab="You" else authDialog=true}){Icon(Icons.Default.AccountCircle,null,tint=ACCENT)}
    },
    colors=TopAppBarDefaults.centerAlignedTopAppBarColors(containerColor=BG)
   )
  },
  bottomBar={
   NavigationBar(containerColor=SURFACE){
    listOf("Home" to Icons.Default.Home,"Discover" to Icons.Default.Explore,"Create" to Icons.Default.AddCircle,"People" to Icons.Default.Groups,"You" to Icons.Default.Person).forEach{(label,icon)->
     NavigationBarItem(selected=tab==label,onClick={if(label=="Create"){if(signed)publish=true else authDialog=true}else tab=label},icon={Icon(icon,label)},label={Text(label)})
    }
   }
  }
 ){padding->
 when(tab){
 "Home"->LazyColumn(Modifier.fillMaxSize().padding(padding),contentPadding=PaddingValues(16.dp),verticalArrangement=Arrangement.spacedBy(12.dp)){
  item{Column(Modifier.fillMaxWidth().background(SURFACE,RoundedCornerShape(22.dp)).padding(20.dp)){Text("YOUR WORLD IN MOTION",color=ACCENT,fontWeight=FontWeight.Bold);Text("Discover. Create. Belong.",color=Color.White,fontSize=25.sp,fontWeight=FontWeight.ExtraBold);Text(if(channelName.isBlank())"Public GEN Z VID feed"else"Posting as "+channelName+" · @"+handle,color=Color.LightGray);Row{listOf("for_you","following","latest").forEach{mode->FilterChip(selected=feedMode==mode,onClick={feedMode=mode},label={Text(mode.replace("_"," "))})}};Button(onClick={scope.launch{loadFeed()}},colors=ButtonDefaults.buttonColors(containerColor=ACCENT,contentColor=BG)){Text("Refresh feed")}}}
  if(busy)item{LinearProgressIndicator(Modifier.fillMaxWidth())}
  if(feed.isEmpty()&&!busy)item{Text("No posts available yet. Sign in and publish the first post.",color=Color.LightGray)}
  items(feed,key={it.id}){post->Column(Modifier.fillMaxWidth().background(SURFACE,RoundedCornerShape(18.dp)).padding(16.dp),verticalArrangement=Arrangement.spacedBy(8.dp)){
   Text(post.data.optString("channel_name","GEN Z VID"),color=ACCENT,fontWeight=FontWeight.Bold)
   Text(post.data.optString("title").ifBlank{post.data.optString("description")},color=Color.White,fontSize=17.sp)
   if(post.data.optString("description").isNotBlank()&&post.data.optString("title").isNotBlank())Text(post.data.optString("description"),color=Color.LightGray)
   if(post.data.optString("media_url").isNotBlank())Text("Media: "+post.data.optString("media_url"),color=ACCENT,fontSize=12.sp)
   post.data.optJSONArray("poll")?.let{poll->if(poll.length()>0){Text("Poll",color=ACCENT,fontWeight=FontWeight.Bold);for(index in 0 until poll.length()){Button(onClick={scope.launch{runCatching{repo.vote(post.id,channelId?:throw Exception("Select a channel."),index)}.onSuccess{notice="Vote submitted"}.onFailure{notice=it.message}}},enabled=!post.data.optBoolean("poll_closed")){Text(poll.optString(index))}}}}
   Row{TextButton(onClick={scope.launch{runCatching{repo.react(post.id,channelId?:throw Exception("Select a channel first."),1)}.onSuccess{notice="Liked"}.onFailure{notice=it.message}}}){Text("♡ Like")};TextButton(onClick={selected=post;scope.launch{runCatching{postComments=repo.comments(post.id);channelId?.let{repo.history(it,post.id)}}.onFailure{notice=it.message}}}){Text("Comment")};TextButton(onClick={scope.launch{runCatching{repo.saveToLibrary(channelId?:throw Exception("Select a channel."),post.id)}.onSuccess{notice="Saved"}.onFailure{notice=it.message}}}){Text("Save")}}
  }}
 }
 "Discover"->Column(Modifier.fillMaxSize().padding(padding).padding(20.dp),verticalArrangement=Arrangement.spacedBy(12.dp)){Text("Discover creators",color=Color.White,fontSize=24.sp,fontWeight=FontWeight.Bold);OutlinedTextField(query,{query=it},modifier=Modifier.fillMaxWidth(),label={Text("Channel username")});Button(onClick={scope.launch{busy=true;runCatching{repo.channelByHandle(query)}.onSuccess{target->if(target==null)notice="Channel not found"else if(channelId==null)notice="Create your channel before following"else{repo.follow(channelId!!,target.id,true);notice="Following @"+target.data.optString("handle")}}.onFailure{notice=it.message};busy=false}},enabled=query.trim().length>=3){Text("Find & Follow")}}
 "People"->LazyColumn(Modifier.fillMaxSize().padding(padding).padding(16.dp)){item{Text("Your channels",color=Color.White,fontSize=23.sp,fontWeight=FontWeight.Bold);Button(onClick={createChannel=true}){Text("Create channel")}};items(channels){c->Text(c.data.optString("name")+" · @"+c.data.optString("handle"),Modifier.fillMaxWidth().background(SURFACE,RoundedCornerShape(12.dp)).clickable{scope.launch{runCatching{repo.setActiveChannel(c.id);channelId=c.id;channelName=c.data.optString("name");handle=c.data.optString("handle")}.onFailure{notice=it.message}}}.padding(16.dp),color=Color.White)};item{Button(onClick={scope.launch{runCatching{following=repo.following(channelId?:throw Exception("Select a channel."))}.onFailure{notice=it.message}}}){Text("Load following")};Text("Following: "+following.size,color=ACCENT)};items(following){Text(it.data.optString("target"),color=Color.White)}}
  else -> Column(
   Modifier.fillMaxSize().padding(padding).padding(20.dp),
   verticalArrangement = Arrangement.spacedBy(12.dp)
  ) {
   Text("Your account", color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Bold)
   Text(if (signed) "$channelName · @$handle" else "Not signed in", color = ACCENT)
   Text(auth.session?.email.orEmpty(), color = Color.LightGray)
   if (signed) {
    Text("Followers: ${stats["followers"] ?: 0} · Following: ${stats["following"] ?: 0} · Posts: ${stats["posts"] ?: 0}", color = ACCENT, fontSize = 12.sp)
    Button(onClick = { edit = true }) { Text("Edit channel profile") }
    Button(onClick = { createChannel = true }) { Text("Create channel") }
    OutlinedButton(onClick = { privacyOpen = true }) { Text("Profile privacy") }
    OutlinedButton(onClick = { closeFriendsOpen = true }) { Text("Close friends") }
    OutlinedButton(onClick = { securityOpen = true }) { Text("Account security · MFA") }
    OutlinedButton(onClick = {
     scope.launch {
      runCatching {
       val id = channelId ?: throw Exception("Select a channel.")
       val ch = repo.channel(id)
       val next = if (ch.optString("visibility") == "private") "public" else "private"
       repo.setProfileVisibility(id, next)
       notice = "Profile visibility: $next"
      }.onFailure { notice = it.message }
     }
    }) { Text("Toggle private profile") }
    OutlinedButton(onClick = {
     val url = repo.shareableProfileUrl(handle)
     (context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager)
      .setPrimaryClip(ClipData.newPlainText("GEN Z VID profile", url))
     notice = "Profile link copied"
    }) { Text("Copy profile link") }
    OutlinedButton(onClick = {
     scope.launch {
      runCatching { auth.signOut() }.onFailure { notice = it.message }
      signed = false
     }
    }) { Text("Sign out") }
   } else {
    Button(onClick = { authDialog = true }) { Text("Sign in / Register") }
   }
  }
 }
 }
 }
 if(closeFriendsOpen)CloseFriendsDialog(privacy,repo,channelId?:"",{closeFriendsOpen=false},{notice=it})
 if(securityOpen)MfaSettingsDialog(mfa,{securityOpen=false},{notice=it})
 if(privacyOpen)ProfilePrivacyDialog(privacy,channelId?:"",{privacyOpen=false},{notice=it})
 if(authDialog)AuthDialog(auth,google,{authDialog=false}){signed=true;authDialog=false;tab="You"}
 if(createChannel)ChannelDialog({createChannel=false}){n,h->scope.launch{runCatching{repo.createChannel(n,h)}.onSuccess{id->createChannel=false;channelId=id;channelName=n;handle=h;loadChannels();loadFeed();notice="Channel created"}.onFailure{notice=it.message}}}
 if(edit)EditDialog(channelName,handle,{edit=false}){n,bio,h->scope.launch{runCatching{val id=channelId?:throw Exception("Select a channel.");repo.updateChannel(id,JSONObject().put("name",n).put("description",bio));if(h!=handle)repo.setHandle(id,h);channelName=n;handle=h;edit=false;notice="Profile updated"}.onFailure{notice=it.message}}}
 if(publish)PublishDialog({publish=false},{fields->scope.launch{runCatching{repo.publish(channelId?:throw Exception("Create a channel first."),fields)}.onSuccess{publish=false;notice="Published";loadFeed()}.onFailure{notice=it.message}}},{fields->scope.launch{runCatching{repo.saveDraft(channelId?:throw Exception("Create a channel first."),fields)}.onSuccess{notice="Draft saved"}.onFailure{notice=it.message}}})
 selected?.let{p->AlertDialog(onDismissRequest={selected=null},title={Text("Post discussion")},text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)){OutlinedTextField(comment,{comment=it},label={Text("Your comment")});postComments.forEach{row->Text(row.data.optString("name")+": "+row.data.optString("text"),color=Color.LightGray,fontSize=12.sp)}}},confirmButton={Button(onClick={scope.launch{runCatching{repo.addComment(p.id,channelId?:throw Exception("Select a channel."),channelName,comment)}.onSuccess{comment="";postComments=repo.comments(p.id);notice="Comment posted"}.onFailure{notice=it.message}}},enabled=comment.isNotBlank()){Text("Send")}},dismissButton={Row{if(p.data.optString("owner_uid")==auth.session?.userId)TextButton(onClick={scope.launch{runCatching{repo.deletePost(p.id)}.onSuccess{selected=null;loadFeed();notice="Post deleted"}.onFailure{notice=it.message}}}){Text("Delete post")};TextButton(onClick={selected=null}){Text("Close")}}})}
 }
}
@Composable private fun AuthDialog(auth:SupabaseAuthRepository,google:()->Unit,close:()->Unit,success:()->Unit){
 var mode by remember{mutableStateOf("Sign in")};var email by remember{mutableStateOf("")};var password by remember{mutableStateOf("")};var name by remember{mutableStateOf("")};var error by remember{mutableStateOf<String?>(null)};var busy by remember{mutableStateOf(false)};val scope=rememberCoroutineScope()
 AlertDialog(onDismissRequest=close,title={Text(mode)},text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)){if(mode=="Register")OutlinedTextField(name,{name=it},label={Text("Name")});OutlinedTextField(email,{email=it},label={Text("Email")});if(mode!="Reset")OutlinedTextField(password,{password=it},label={Text("Password")},visualTransformation=PasswordVisualTransformation());error?.let{Text(it,color=Color.Red)};TextButton(onClick={mode=if(mode=="Register")"Sign in"else"Register"}){Text("Switch sign in / register")};TextButton(onClick={mode="Reset"}){Text("Forgot password")};TextButton(onClick={scope.launch{runCatching{auth.magicLink(email)}.onSuccess{error="Magic link requested"}.onFailure{error=it.message}}}){Text("Send magic link")};OutlinedButton(onClick=google){Text("Continue with Google")}}},confirmButton={Button(enabled=!busy&&email.contains("@")&&(mode=="Reset"||password.length>=6),onClick={scope.launch{busy=true;runCatching{when(mode){"Register"->auth.signUp(email,password,name);"Reset"->{auth.resetPassword(email);null};else->auth.signIn(email,password)}}.onSuccess{if(mode=="Reset")error="Reset link requested"else if(mode=="Register"&&it==null)error="Check your email"else success()}.onFailure{error=it.message};busy=false}}){Text(if(busy)"Please wait"else mode)}},dismissButton={TextButton(onClick=close){Text("Cancel")}})
}
@Composable private fun ChannelDialog(close:()->Unit,create:(String,String)->Unit){var name by remember{mutableStateOf("")};var handle by remember{mutableStateOf("")};AlertDialog(onDismissRequest=close,title={Text("Create channel")},text={Column{OutlinedTextField(name,{name=it},label={Text("Channel name")});OutlinedTextField(handle,{handle=it},label={Text("Username")})}},confirmButton={Button(onClick={create(name,handle)},enabled=name.length>=2&&handle.length>=3){Text("Create")}},dismissButton={TextButton(onClick=close){Text("Cancel")}})}
@Composable private fun EditDialog(name:String,handle:String,close:()->Unit,save:(String,String,String)->Unit){var n by remember(name){mutableStateOf(name)};var h by remember(handle){mutableStateOf(handle)};var bio by remember{mutableStateOf("")};AlertDialog(onDismissRequest=close,title={Text("Edit profile")},text={Column{OutlinedTextField(n,{n=it},label={Text("Name")});OutlinedTextField(h,{h=it},label={Text("Username")});OutlinedTextField(bio,{bio=it},label={Text("Bio")})}},confirmButton={Button(onClick={save(n,bio,h)}){Text("Save")}},dismissButton={TextButton(onClick=close){Text("Cancel")}})}
@Composable private fun PublishDialog(close:()->Unit,publish:(JSONObject)->Unit,draft:(JSONObject)->Unit){var title by remember{mutableStateOf("")};var desc by remember{mutableStateOf("")};var media by remember{mutableStateOf("")};var kind by remember{mutableStateOf("community")};var audience by remember{mutableStateOf("public")};val fields={JSONObject().put("title",title).put("description",desc).put("media_url",media).put("kind",kind).put("visibility",audience)};AlertDialog(onDismissRequest=close,title={Text("Create post")},text={Column(verticalArrangement=Arrangement.spacedBy(6.dp)){OutlinedTextField(title,{title=it},label={Text("Title")});OutlinedTextField(desc,{desc=it},label={Text("Description")});OutlinedTextField(media,{media=it},label={Text("Media HTTPS URL")});Row{listOf("community","video","short","status").forEach{FilterChip(selected=kind==it,onClick={kind=it},label={Text(it)})}};Row{listOf("public","unlisted","friends","members","only_you").forEach{FilterChip(selected=audience==it,onClick={audience=it},label={Text(it)})}}}},confirmButton={Button(onClick={publish(fields())},enabled=title.isNotBlank()||desc.isNotBlank()||media.startsWith("https://")){Text("Publish")}},dismissButton={Row{TextButton(onClick={draft(fields())}){Text("Save draft")};TextButton(onClick=close){Text("Cancel")}}})}
