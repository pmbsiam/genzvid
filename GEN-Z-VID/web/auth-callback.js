import {createClient} from './vendor/supabase.js';
import {supabaseConfig} from '/supabase-config.js';
import {finishDesktopSignIn} from '/desktop-auth-bridge.js?v=3';
const status=document.getElementById('status');
const client=createClient(supabaseConfig.url,supabaseConfig.publishableKey,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}});
async function completeSignIn(){
 const query=new URLSearchParams(location.search),recovery=query.get('flow')==='recovery'||new URLSearchParams(location.hash.slice(1)).get('type')==='recovery';
 const {data,error}=await client.auth.getSession();
 if(error)throw error;
 let session=data.session;
 if(!session&&query.get('code')){const result=await client.auth.exchangeCodeForSession(query.get('code'));if(result.error)throw result.error;session=result.data.session}
 // Never leave credentials in the browser address bar after the SDK consumes them.
 history.replaceState(null,'',location.pathname);
 if(query.get('error')||query.get('error_description'))throw new Error('Sign-in was cancelled or declined. Return to GEN Z VID and try again.');
 if(!session?.access_token)throw new Error('No login session was returned. Please start sign-in again from GEN Z VID.');
 if(recovery){location.replace('/settings?account=recovery');return}
 status.textContent='Signed in. Opening GEN Z VID…';
 if(await finishDesktopSignIn(session))return;
 location.replace('/');
}
completeSignIn().catch(()=>{history.replaceState(null,'',location.pathname);status.textContent='Sign-in could not be completed. Return to GEN Z VID and start a fresh sign-in.';document.getElementById('retry').hidden=false});
