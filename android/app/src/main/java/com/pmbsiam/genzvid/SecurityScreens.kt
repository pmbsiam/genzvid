package com.pmbsiam.genzvid

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.pmbsiam.genzvid.data.*
import kotlinx.coroutines.launch

@Composable
fun MfaSettingsDialog(repo:MfaRepository,onClose:()->Unit,onMessage:(String)->Unit){
 val scope=rememberCoroutineScope()
 var factors by remember{mutableStateOf(emptyList<MfaFactor>())}
 var enrollment by remember{mutableStateOf<TotpEnrollment?>(null)}
 var challenge by remember{mutableStateOf("")}
 var code by remember{mutableStateOf("")}
 var recovery by remember{mutableStateOf(emptyList<String>())}
 var error by remember{mutableStateOf<String?>(null)}
 var busy by remember{mutableStateOf(false)}
 fun reload(){scope.launch{runCatching{repo.factors()}.onSuccess{factors=it}.onFailure{error=it.message}}}
 LaunchedEffect(Unit){reload()}
 AlertDialog(onDismissRequest=onClose,title={Text("Account security · MFA")},text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)){
  Text("Authenticator factors")
  if(factors.isEmpty())Text("No authenticator factor found.") else factors.forEach{Text(it.friendlyName+" · "+it.status,color=Color(0xFF48E2C4))}
  enrollment?.let{Text("Setup secret: "+it.secret,color=Color(0xFF48E2C4));Text(it.uri,fontSize=10.sp)}
  OutlinedTextField(code,{code=it.filter(Char::isDigit).take(6)},label={Text("6-digit authenticator code")})
  error?.let{Text(it,color=MaterialTheme.colorScheme.error)}
  Button(enabled=!busy,onClick={scope.launch{busy=true;runCatching{val e=repo.enrollTotp();enrollment=e;challenge=repo.challenge(e.factorId)}.onFailure{error=it.message};busy=false}}){Text("Set up authenticator")}
  Button(enabled=!busy&&enrollment!=null&&code.length==6,onClick={scope.launch{busy=true;runCatching{repo.verify(enrollment!!.factorId,challenge,code);error="Authenticator verified";reload()}.onFailure{error=it.message};busy=false}}){Text("Verify code")}
  OutlinedButton(enabled=!busy,onClick={scope.launch{busy=true;runCatching{recovery=repo.generateRecoveryCodes();error="Save these codes securely. They are displayed once."}.onFailure{error=it.message};busy=false}}){Text("Generate recovery codes")}
  if(recovery.isNotEmpty())Text(recovery.joinToString("  "),color=Color(0xFF48E2C4),fontSize=10.sp)
 }},confirmButton={TextButton(onClick=onClose){Text("Done")}})
}

@Composable
fun ProfilePrivacyDialog(repo:ProfilePrivacyRepository,channelId:String,onClose:()->Unit,onMessage:(String)->Unit){
 val scope=rememberCoroutineScope()
 var month by remember{mutableStateOf("1")};var day by remember{mutableStateOf("1")}
 var birthdayVisibility by remember{mutableStateOf("private")}
 var relationship by remember{mutableStateOf("single")};var relationshipVisibility by remember{mutableStateOf("private")}
 var error by remember{mutableStateOf<String?>(null)};var busy by remember{mutableStateOf(false)}
 LaunchedEffect(channelId){if(channelId.isNotBlank())runCatching{repo.load(channelId)}.onSuccess{(b,r)->if(b!=null){month=b.month.toString();day=b.day.toString();birthdayVisibility=b.visibility};if(r!=null){relationship=r.status;relationshipVisibility=r.visibility}}.onFailure{error=it.message}}
 AlertDialog(onDismissRequest=onClose,title={Text("Profile privacy")},text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)){
  Text("Birthday (month/day only)")
  Row{OutlinedTextField(month,{month=it.filter(Char::isDigit).take(2)},modifier=Modifier.weight(1f),label={Text("Month")});Spacer(Modifier.width(8.dp));OutlinedTextField(day,{day=it.filter(Char::isDigit).take(2)},modifier=Modifier.weight(1f),label={Text("Day")})}
  Text("Birthday visibility")
  Row{listOf("private","channel_viewers").forEach{FilterChip(selected=birthdayVisibility==it,onClick={birthdayVisibility=it},label={Text(if(it=="private")"Only me"else"Channel viewers")})}}
  Text("Relationship status")
  Row{listOf("single","in_relationship","married","complicated").forEach{FilterChip(selected=relationship==it,onClick={relationship=it},label={Text(it.replace("_"," "))})}}
  Text("Relationship visibility")
  Row{listOf("private","channel_viewers").forEach{FilterChip(selected=relationshipVisibility==it,onClick={relationshipVisibility=it},label={Text(if(it=="private")"Only me"else"Channel viewers")})}}
  error?.let{Text(it,color=MaterialTheme.colorScheme.error)}
 }},confirmButton={Button(enabled=!busy&&channelId.isNotBlank(),onClick={scope.launch{busy=true;runCatching{repo.saveBirthday(channelId,month.toInt(),day.toInt(),birthdayVisibility);repo.saveRelationship(channelId,relationship,relationshipVisibility)}.onSuccess{onMessage("Profile privacy saved")}.onFailure{error=it.message};busy=false}}){Text("Save privacy")}},dismissButton={TextButton(onClick=onClose){Text("Close")}})
}


@Composable
fun CloseFriendsDialog(privacy:ProfilePrivacyRepository,data:SupabaseDataRepository,channelId:String,onClose:()->Unit,onMessage:(String)->Unit){
 val scope=rememberCoroutineScope();var handle by remember{mutableStateOf("")};var friends by remember{mutableStateOf(emptyList<String>())};var error by remember{mutableStateOf<String?>(null)};var busy by remember{mutableStateOf(false)}
 fun reload(){scope.launch{runCatching{privacy.closeFriends(channelId)}.onSuccess{friends=it}.onFailure{error=it.message}}}
 LaunchedEffect(channelId){reload()}
 AlertDialog(onDismissRequest=onClose,title={Text("Close friends")},text={Column(verticalArrangement=Arrangement.spacedBy(8.dp)){
  Text("Only mutual follows can be added. The backend checks ownership and mutual-follow rules.")
  OutlinedTextField(handle,{handle=it},label={Text("Channel username")},singleLine=true)
  Button(enabled=!busy&&handle.trim().length>=3,onClick={scope.launch{busy=true;runCatching{val target=data.channelByHandle(handle)?:throw Exception("Channel not found.");privacy.addCloseFriend(channelId,target.id)}.onSuccess{handle="";reload();onMessage("Close friend added")}.onFailure{error=it.message};busy=false}}){Text("Add close friend")}
  friends.forEach{id->Row(verticalAlignment=androidx.compose.ui.Alignment.CenterVertically){Text(id,modifier=Modifier.weight(1f),fontSize=12.sp);TextButton(onClick={scope.launch{runCatching{privacy.removeCloseFriend(channelId,id)}.onSuccess{reload();onMessage("Close friend removed")}.onFailure{error=it.message}}}){Text("Remove")}}}
  error?.let{Text(it,color=MaterialTheme.colorScheme.error)}
 }},confirmButton={TextButton(onClick=onClose){Text("Done")}})
}
