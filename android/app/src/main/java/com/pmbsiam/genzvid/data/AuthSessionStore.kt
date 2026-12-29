package com.pmbsiam.genzvid.data

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class AuthSessionStore(context:Context) {
 private val prefs=context.applicationContext.getSharedPreferences("genzvid_auth_v1",Context.MODE_PRIVATE)
 private val alias="genzvid.auth.session.v1"
 private fun key():SecretKey {
  val store=KeyStore.getInstance("AndroidKeyStore").apply{load(null)}
  val existing=store.getKey(alias,null) as? SecretKey
  if(existing!=null)return existing
  val generator=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore")
  generator.init(KeyGenParameterSpec.Builder(alias,KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
   .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).setRandomizedEncryptionRequired(true).build())
  return generator.generateKey()
 }
 fun save(session:AuthSession){
  val json=JSONObject().put("access_token",session.accessToken).put("refresh_token",session.refreshToken)
   .put("user_id",session.userId).put("email",session.email).put("expires_at",session.expiresAt)
  val cipher=Cipher.getInstance("AES/GCM/NoPadding");cipher.init(Cipher.ENCRYPT_MODE,key())
  val encrypted=cipher.doFinal(json.toString().toByteArray(Charsets.UTF_8))
  prefs.edit().putString("iv",Base64.encodeToString(cipher.iv,Base64.NO_WRAP))
   .putString("data",Base64.encodeToString(encrypted,Base64.NO_WRAP)).apply()
 }
 fun load():AuthSession?=runCatching{
  val iv=prefs.getString("iv",null)?:return null
  val data=prefs.getString("data",null)?:return null
  val cipher=Cipher.getInstance("AES/GCM/NoPadding")
  cipher.init(Cipher.DECRYPT_MODE,key(),GCMParameterSpec(128,Base64.decode(iv,Base64.NO_WRAP)))
  val json=JSONObject(String(cipher.doFinal(Base64.decode(data,Base64.NO_WRAP)),Charsets.UTF_8))
  AuthSession(json.getString("access_token"),json.optString("refresh_token"),json.getString("user_id"),json.optString("email").takeIf{it.isNotBlank()},json.optLong("expires_at"))
 }.getOrElse{clear();null}
 fun clear(){prefs.edit().clear().apply()}
}
