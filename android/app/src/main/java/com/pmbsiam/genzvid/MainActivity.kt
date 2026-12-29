package com.pmbsiam.genzvid

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.pmbsiam.genzvid.data.SupabaseAuthRepository
import kotlinx.coroutines.launch

private val Ink=Color(0xFF090B16)
private val Panel=Color(0xFF15192A)
private val Violet=Color(0xFF9A72FF)
private val Mint=Color(0xFF42E3C2)

class MainActivity:ComponentActivity(){
 private val auth by lazy{SupabaseAuthRepository()}
 override fun onCreate(savedInstanceState:Bundle?){super.onCreate(savedInstanceState);intent?.data?.let{auth.acceptOAuthCallback(it.toString())};setContent{GenZVidApp(auth){openGoogleOAuth()}}}
 override fun onNewIntent(intent:Intent){super.onNewIntent(intent);setIntent(intent);intent.data?.let{auth.acceptOAuthCallback(it.toString())}}
 private fun openGoogleOAuth(){startActivity(Intent(Intent.ACTION_VIEW,Uri.parse(BuildConfig.SUPABASE_URL.trimEnd('/')+"/auth/v1/authorize?provider=google&redirect_to=genzvid://auth")))}
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun GenZVidApp(auth:SupabaseAuthRepository,onGoogle:()->Unit){
 var tab by remember{mutableStateOf("Home")};var authOpen by remember{mutableStateOf(false)}
 var signed by remember{mutableStateOf(auth.session!=null)};val scope=rememberCoroutineScope();var notice by remember{mutableStateOf<String?>(null)}
 MaterialTheme(colorScheme=darkColorScheme(background=Ink,surface=Panel,primary=Violet,secondary=Mint,onBackground=Color.White,onSurface=Color.White)){
  Scaffold(containerColor=Ink,topBar={CenterAlignedTopAppBar(title={Brand()},navigationIcon={IconButton(onClick={notice="Menu sections will be enabled as their native modules ship."}){Icon(Icons.Default.Menu,null,tint=Color.White)}},actions={IconButton(onClick={authOpen=true}){Icon(Icons.Default.AccountCircle,null,tint=Mint)}},colors=TopAppBarDefaults.centerAlignedTopAppBarColors(containerColor=Ink))},
   bottomBar={NavigationBar(containerColor=Panel){listOf("Home" to Icons.Default.Home,"Shorts" to Icons.Default.Bolt,"Create" to Icons.Default.AddCircle,"Inbox" to Icons.Default.Mail,"You" to Icons.Default.Person).forEach{(n,i)->NavigationBarItem(selected=tab==n,onClick={if(n=="Create"&&!signed)authOpen=true else tab=n},icon={Icon(i,n)},label={Text(n)},colors=NavigationBarItemDefaults.colors(selectedIconColor=Mint,indicatorColor=Color(0xFF29334B),selectedTextColor=Mint))}}}
  ){p->Box(Modifier.fillMaxSize().padding(p)){when(tab){
   "Home"->Home(onSearch={tab="Search"},onSignIn={authOpen=true})
   "Shorts"->Coming("Shorts","Native vertical video playback and gestures are in a later verified batch.")
   "Create"->Coming("Create","Native capture, media picker and upload pipeline are being built.")
   "Inbox"->Coming("Inbox","Private messaging will connect to the existing GEN Z VID data model.")
   "Search"->SearchPage()
   else->Profile(signed,auth.session?.email,{authOpen=true}){scope.launch{runCatching{auth.signOut()}.onFailure{notice=it.message};signed=false}}
  }}}
  if(authOpen)AuthDialog(auth,onGoogle,{authOpen=false}){signed=true;authOpen=false;tab="You"}
  notice?.let{n->LaunchedEffect(n){SnackbarHostState().showSnackbar(n);notice=null}}
 }
}

@Composable private fun Brand(){Row(verticalAlignment=Alignment.CenterVertically){Text("GEN",fontWeight=FontWeight.Black,color=Color.White);Text(" Z ",fontWeight=FontWeight.Black,color=Mint);Text("VID",fontWeight=FontWeight.Black,color=Color.White)}}
@Composable private fun Home(onSearch:()->Unit,onSignIn:()->Unit){
 Column(Modifier.fillMaxSize().padding(18.dp),verticalArrangement=Arrangement.spacedBy(16.dp)){
  Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(28.dp)).background(Brush.linearGradient(listOf(Color(0xFF32205E),Color(0xFF142B40),Color(0xFF10231F)))).padding(22.dp),verticalArrangement=Arrangement.spacedBy(12.dp)){
   Text("YOUR WORLD IN MOTION",color=Mint,fontSize=11.sp,fontWeight=FontWeight.Bold)
   Text("Discover. Create. Belong.",color=Color.White,fontSize=28.sp,fontWeight=FontWeight.ExtraBold)
   Text("A true native Android experience — not a website inside an app.",color=Color(0xFFD8D9E7))
   Button(onClick=onSearch,colors=ButtonDefaults.buttonColors(containerColor=Mint,contentColor=Ink)){Text("Explore");Icon(Icons.Default.ArrowForward,null)}
  }
  Text("Your feed",color=Color.White,fontSize=21.sp,fontWeight=FontWeight.Bold)
  EmptyCard("Your feed is ready for your account","Sign in to continue. Live feed data will be enabled after the existing website schema and access rules are mapped to the native client.",Icons.Default.PlayCircle)
  OutlinedButton(onClick=onSignIn,modifier=Modifier.fillMaxWidth()){Icon(Icons.Default.Login,null);Text("  Sign in / Create account")}
  Text("Made for creators",color=Color.White,fontWeight=FontWeight.Bold,fontSize=18.sp)
  Tile("Channels & profiles","Creator identity and audience tools",Icons.Default.AccountBox)
  Tile("Short videos & live","Native video and broadcast modules",Icons.Default.Bolt)
  Tile("Community & messaging","Connect with creators and friends",Icons.Default.Groups)
 }
}
@Composable private fun SearchPage(){var q by remember{mutableStateOf("")};Column(Modifier.fillMaxSize().padding(20.dp),verticalArrangement=Arrangement.spacedBy(14.dp)){Text("Search GEN Z VID",color=Color.White,fontSize=24.sp,fontWeight=FontWeight.Bold);OutlinedTextField(q,{q=it},modifier=Modifier.fillMaxWidth(),singleLine=true,placeholder={Text("Videos, creators, hashtags")},leadingIcon={Icon(Icons.Default.Search,null)});EmptyCard("Search connection pending","Search endpoints and visibility rules are being mapped before live results are shown.",Icons.Default.TravelExplore)}}
@Composable private fun Profile(signed:Boolean,email:String?,onSignIn:()->Unit,onSignOut:()->Unit){Column(Modifier.fillMaxSize().padding(20.dp),verticalArrangement=Arrangement.spacedBy(16.dp)){Text("Your space",color=Color.White,fontSize=25.sp,fontWeight=FontWeight.Bold);Row(verticalAlignment=Alignment.CenterVertically){Box(Modifier.size(60.dp).clip(CircleShape).background(Brush.linearGradient(listOf(Violet,Mint))),contentAlignment=Alignment.Center){Icon(Icons.Default.Person,null,tint=Ink,modifier=Modifier.size(34.dp))};Spacer(Modifier.width(12.dp));Column{Text(if(signed)email?:"Signed in" else "Welcome to GEN Z VID",color=Color.White,fontWeight=FontWeight.Bold);Text(if(signed)"Account connected" else "Sign in to manage your channel",color=Color.LightGray)}};if(signed)Button(onClick=onSignOut,modifier=Modifier.fillMaxWidth()){Text("Sign out")}else Button(onClick=onSignIn,modifier=Modifier.fillMaxWidth()){Text("Sign in / Register")};Tile("Profile editor","Display name, username, bio, links and privacy controls",Icons.Default.Edit);Tile("Account security","Password, email verification, MFA and recovery support",Icons.Default.Security)}}
@Composable private fun Coming(title:String,desc:String){Column(Modifier.fillMaxSize().padding(24.dp),verticalArrangement=Arrangement.Center,horizontalAlignment=Alignment.CenterHorizontally){Icon(Icons.Default.AutoAwesome,null,tint=Violet,modifier=Modifier.size(54.dp));Text(title,color=Color.White,fontSize=25.sp,fontWeight=FontWeight.Bold);Text(desc,color=Color.LightGray)}}
@Composable private fun EmptyCard(title:String,body:String,icon:androidx.compose.ui.graphics.vector.ImageVector){Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Panel).padding(20.dp),verticalArrangement=Arrangement.spacedBy(9.dp)){Icon(icon,null,tint=Mint,modifier=Modifier.size(30.dp));Text(title,color=Color.White,fontWeight=FontWeight.Bold,fontSize=17.sp);Text(body,color=Color(0xFFB7BED1),fontSize=13.sp)}}
@Composable private fun Tile(title:String,body:String,icon:androidx.compose.ui.graphics.vector.ImageVector){Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(Panel).padding(16.dp),verticalAlignment=Alignment.CenterVertically){Icon(icon,null,tint=Violet,modifier=Modifier.size(28.dp));Spacer(Modifier.width(14.dp));Column{Text(title,color=Color.White,fontWeight=FontWeight.SemiBold);Text(body,color=Color.LightGray,fontSize=12.sp)}}}

@Composable private fun AuthDialog(auth:SupabaseAuthRepository,onGoogle:()->Unit,onClose:()->Unit,onSuccess:()->Unit){
 var mode by remember{mutableStateOf("Sign in")};var email by remember{mutableStateOf("")};var password by remember{mutableStateOf("")};var name by remember{mutableStateOf("")};var busy by remember{mutableStateOf(false)};var error by remember{mutableStateOf<String?>(null)};val scope=rememberCoroutineScope()
 AlertDialog(onDismissRequest=onClose,title={Text(if(mode=="Register")"Create account" else if(mode=="Reset")"Reset password" else "Welcome back")},text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)){
  if(mode=="Register")OutlinedTextField(name,{name=it},label={Text("Display name")},singleLine=true)
  OutlinedTextField(email,{email=it},label={Text("Email")},singleLine=true)
  if(mode!="Reset")OutlinedTextField(password,{password=it},label={Text("Password")},visualTransformation=PasswordVisualTransformation(),singleLine=true)
  error?.let{Text(it,color=MaterialTheme.colorScheme.error,fontSize=12.sp)}
  TextButton(onClick={mode=if(mode=="Register")"Sign in" else "Register";error=null}){Text(if(mode=="Register")"Already registered? Sign in" else "Create an account")}
  TextButton(onClick={mode="Reset";error=null}){Text("Forgot password?")}
  TextButton(onClick={scope.launch{runCatching{auth.magicLink(email)}.onSuccess{error="Magic link requested. Check your email."}.onFailure{error=it.message}}}){Text("Send magic link")}
  OutlinedButton(onClick=onGoogle,modifier=Modifier.fillMaxWidth()){Icon(Icons.Default.AccountCircle,null);Text("  Continue with Google")}
 }},confirmButton={Button(enabled=!busy&&email.contains("@")&&(mode=="Reset"||password.length>=6),onClick={scope.launch{busy=true;error=null;runCatching{when(mode){"Register"->auth.signUp(email,password,name);"Reset"->{auth.resetPassword(email);null};else->auth.signIn(email,password)}}.onSuccess{if(mode=="Reset")error="Reset email requested." else if(mode=="Register"&&it==null)error="Check your email to confirm registration." else onSuccess()}.onFailure{error=it.message};busy=false}}){if(busy)CircularProgressIndicator(Modifier.size(18.dp),strokeWidth=2.dp)else Text(if(mode=="Register")"Create account" else if(mode=="Reset")"Send reset link" else "Sign in")}},dismissButton={TextButton(onClick=onClose){Text("Close")}})
}
