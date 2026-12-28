package com.pmbsiam.genzvid

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

private const val SUPABASE_URL = "https://qudvzcpdxxsmazcultpg.supabase.co"
private const val SUPABASE_KEY = "sb_publishable_J4vs-cWLwZwcF_3i-NwndA_DnC7bNKH"
private val JSON_MEDIA = "application/json; charset=utf-8".toMediaType()
private val APP_BG = Color(0xFF090B18)
private val APP_PANEL = Color(0xFF171A2B)
private val APP_ACCENT = Color(0xFF8B7CFF)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val vault = SessionVault(this)
        val api = GenZVidApi()
        setContent {
            MaterialTheme(colorScheme = darkColorScheme(
                primary = APP_ACCENT,
                background = APP_BG,
                surface = APP_PANEL,
                onBackground = Color.White,
                onSurface = Color.White
            )) {
                Surface(Modifier.fillMaxSize(), color = APP_BG) {
                    GenZVidRoot(api = api, vault = vault)
                }
            }
        }
    }
}

private data class FeedPost(
    val id: String,
    val title: String,
    val creator: String,
    val body: String
)

private class SessionVault(context: Context) {
    private val preferences = EncryptedSharedPreferences.create(
        context,
        "genzvid_session",
        MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
    )

    fun accessToken(): String? = preferences.getString("access_token", null)

    fun save(accessToken: String, refreshToken: String?) {
        preferences.edit()
            .putString("access_token", accessToken)
            .putString("refresh_token", refreshToken)
            .apply()
    }

    fun clear() = preferences.edit().clear().apply()
}

private class GenZVidApi {
    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(30, TimeUnit.SECONDS)
        .build()

    suspend fun signIn(email: String, password: String): JSONObject = request(
        path = "/auth/v1/token?grant_type=password",
        token = null,
        body = JSONObject().put("email", email.trim()).put("password", password)
    )

    suspend fun loadPublicFeed(accessToken: String): List<FeedPost> {
        val response = request(
            path = "/rest/v1/rpc/gen_public_feed_head",
            token = accessToken,
            body = JSONObject().put("page_size", 12)
        )
        val rows = response.optJSONArray("items") ?: JSONArray()
        return buildList {
            for (index in 0 until rows.length()) {
                val row = rows.optJSONObject(index) ?: continue
                val data = row.optJSONObject("data") ?: JSONObject()
                val title = firstText(data, "title", "caption", "text", "description")
                    .ifBlank { "GEN Z VID post" }
                val creator = firstText(data, "creator_name", "channel_name", "username", "author_name")
                    .ifBlank { "GEN Z VID creator" }
                val body = firstText(data, "description", "caption", "text", "body")
                add(FeedPost(row.optString("id", index.toString()), title, creator, body))
            }
        }
    }

    private fun firstText(data: JSONObject, vararg keys: String): String {
        for (key in keys) {
            val value = data.opt(key)
            if (value is String && value.isNotBlank()) return value
        }
        return ""
    }

    private suspend fun request(path: String, token: String?, body: JSONObject): JSONObject =
        withContext(Dispatchers.IO) {
            val request = Request.Builder()
                .url(SUPABASE_URL + path)
                .header("apikey", SUPABASE_KEY)
                .header("Accept", "application/json")
                .apply { if (token != null) header("Authorization", "Bearer $token") }
                .post(body.toString().toRequestBody(JSON_MEDIA))
                .build()

            client.newCall(request).execute().use { response ->
                val payload = response.body?.string().orEmpty()
                if (!response.isSuccessful) {
                    val message = runCatching {
                        JSONObject(payload).optString("message")
                    }.getOrNull()?.takeIf { it.isNotBlank() }
                    throw IOException(message ?: "Request failed (HTTP ${response.code})")
                }
                if (payload.isBlank()) JSONObject() else JSONObject(payload)
            }
        }
}

@Composable
private fun GenZVidRoot(api: GenZVidApi, vault: SessionVault) {
    var token by remember { mutableStateOf(vault.accessToken()) }
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var posts by remember { mutableStateOf<List<FeedPost>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()

    fun refreshFeed(currentToken: String) {
        scope.launch {
            loading = true
            error = ""
            try {
                posts = api.loadPublicFeed(currentToken)
            } catch (exception: Exception) {
                error = exception.message ?: "Could not load the feed."
            } finally {
                loading = false
            }
        }
    }

    LaunchedEffect(token) {
        token?.let(::refreshFeed)
    }

    if (token == null) {
        Column(
            modifier = Modifier.fillMaxSize().background(APP_BG).padding(24.dp),
            verticalArrangement = Arrangement.Center
        ) {
            Text("GEN Z VID", color = Color.White, fontSize = 34.sp, fontWeight = FontWeight.Black)
            Text("Your world in motion", color = APP_ACCENT, modifier = Modifier.padding(top = 4.dp, bottom = 28.dp))
            OutlinedTextField(
                value = email,
                onValueChange = { email = it },
                label = { Text("Email") },
                singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                modifier = Modifier.fillMaxWidth()
            )
            Spacer(Modifier.height(12.dp))
            OutlinedTextField(
                value = password,
                onValueChange = { password = it },
                label = { Text("Password") },
                singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                modifier = Modifier.fillMaxWidth()
            )
            if (error.isNotBlank()) {
                Text(error, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(top = 10.dp))
            }
            Button(
                onClick = {
                    scope.launch {
                        loading = true
                        error = ""
                        try {
                            val result = api.signIn(email, password)
                            val access = result.optString("access_token")
                            if (access.isBlank()) {
                                error = "Sign-in requires an additional verification step."
                            } else {
                                vault.save(access, result.optString("refresh_token").takeIf(String::isNotBlank))
                                token = access
                            }
                        } catch (exception: Exception) {
                            error = exception.message ?: "Sign in failed."
                        } finally {
                            loading = false
                        }
                    }
                },
                enabled = !loading && email.contains("@") && password.isNotEmpty(),
                modifier = Modifier.fillMaxWidth().padding(top = 18.dp),
                shape = RoundedCornerShape(14.dp)
            ) {
                Text(if (loading) "Signing in…" else "Sign in")
            }
            Text(
                "Native Android · Kotlin + Jetpack Compose · No WebView",
                color = Color.Gray,
                fontSize = 12.sp,
                modifier = Modifier.padding(top = 18.dp)
            )
        }
    } else {
        Column(Modifier.fillMaxSize().background(APP_BG)) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 16.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f)) {
                    Text("GEN Z VID", color = Color.White, fontSize = 24.sp, fontWeight = FontWeight.Black)
                    Text("Home feed", color = APP_ACCENT, fontSize = 12.sp)
                }
                IconButton(onClick = { refreshFeed(token!!) }) {
                    Icon(Icons.Default.Refresh, contentDescription = "Refresh feed", tint = Color.White)
                }
                TextButton(onClick = {
                    vault.clear()
                    token = null
                    posts = emptyList()
                }) { Text("Sign out") }
            }
            if (loading && posts.isEmpty()) LinearProgressIndicator(Modifier.fillMaxWidth())
            if (error.isNotBlank()) {
                Text(error, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(16.dp))
            }
            if (!loading && posts.isEmpty() && error.isBlank()) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text("No public posts available yet.", color = Color.LightGray)
                }
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(14.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    items(posts, key = { it.id }) { post ->
                        Card(
                            colors = CardDefaults.cardColors(containerColor = APP_PANEL),
                            shape = RoundedCornerShape(18.dp)
                        ) {
                            Column(Modifier.fillMaxWidth().padding(16.dp)) {
                                Text(post.creator, color = APP_ACCENT, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                Text(
                                    post.title,
                                    color = Color.White,
                                    fontSize = 18.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier.padding(top = 8.dp)
                                )
                                if (post.body.isNotBlank() && post.body != post.title) {
                                    Text(post.body, color = Color.LightGray, modifier = Modifier.padding(top = 8.dp))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
