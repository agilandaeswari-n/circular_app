import { createClient } from 'npm:@supabase/supabase-js@2';
import { JWT } from 'npm:google-auth-library@9';

const env = (k: string) => Deno.env.get(k)!;

// The web app (Netlify) calls this function from the browser, so it must answer CORS preflight requests.
// Access is still protected by the user's login token checked below, not by the origin.
const corsFor = (req: Request) => ({
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers':
    req.headers.get('Access-Control-Request-Headers') ?? 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Max-Age': '86400',
});

Deno.serve(async (req) => {
  const cors = corsFor(req);
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  const reply = (body: string, status: number) => new Response(body, { status, headers: cors });

  const db = createClient(env('SUPABASE_URL'), env('SUPABASE_SERVICE_ROLE_KEY'));
  const jwt = (req.headers.get('Authorization') ?? '').replace('Bearer ', '');
  const { data: { user } } = await db.auth.getUser(jwt);
  const { id } = await req.json();
  const { data: c } = await db.from('circulars').select().eq('id', id).single();
  // Only the staff member who published the circular can trigger its notification.
  const { data: me } = await db.from('profiles').select('role').eq('id', user?.id).single();
  if (!c || c.created_by !== user?.id || me?.role === 'student') return reply('Forbidden', 403);

  // Who receives it: students in the chosen sections. target_class is 'ALL' or sections joined with ';'.
  const legacy: Record<string, string> = {
    'I BSc CS': 'B.Sc Computer Science - I Year - ', 'II BSc CS': 'B.Sc Computer Science - II Year - ',
    'III BSc CS': 'B.Sc Computer Science - III Year - ', 'I MSc CS': 'M.Sc Computer Science - I Year - ',
    'II MSc CS': 'M.Sc Computer Science - II Year - ',
  };
  const matches = (target: string, cls: string) =>
    target === 'ALL' || target.split(';').includes(cls) || (legacy[target] !== undefined && cls.startsWith(legacy[target]));
  let q = db.from('device_tokens').select('token, profiles!inner(class_name, department, role)')
    .eq('profiles.role', 'student');
  if (c.department !== 'ALL') q = q.eq('profiles.department', c.department);
  const { data: all, error } = await q;
  if (error) return reply(error.message, 500);
  const rows = (all ?? []).filter((r: any) => {
    const p = Array.isArray(r.profiles) ? r.profiles[0] : r.profiles;
    return matches(c.target_class, p?.class_name ?? '');
  });

  const sa = JSON.parse(env('FCM_SERVICE_ACCOUNT'));
  const { access_token } = await new JWT({
    email: sa.client_email, key: sa.private_key,
    scopes: ['https://www.googleapis.com/auth/firebase.messaging'],
  }).authorize();

  let sent = 0;
  for (const { token } of rows ?? []) {
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${access_token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ message: {
        token,
        notification: { title: `${c.priority === 'Urgent' ? 'URGENT: ' : ''}${c.title}`, body: c.gist },
        data: { circularId: c.id },
        android: { priority: 'high' },
      } }),
    });
    if (r.ok) sent++;
    else if (r.status === 404) await db.from('device_tokens').delete().eq('token', token);
  }
  return Response.json({ sent }, { headers: cors });
});
