import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const SUPABASE_URL = "https://wluwbznncbtjlrvwoecj.supabase.co";
const SUPABASE_PUBLISHABLE_KEY = "sb_publishable_MU8UHRTylOG3G6wg58sxOg_UarvmVyx";
const supabase = createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY);
const $ = (id) => document.getElementById(id);
let currentUser = null;
let isAdmin = false;
let remoteExamCache = [];

const authBox = document.createElement("section");
authBox.className = "card";
authBox.style.margin = "20px 0";
authBox.innerHTML = `
  <h2 style="margin-top:0">Student / Admin account</h2>
  <p class="muted" id="authStatus">Sign in or create an account to access the shared question bank.</p>
  <div class="formgrid">
    <div class="field"><label>Full name (for new account)</label><input id="authName" placeholder="Your full name"></div>
    <div class="field"><label>Registration number (optional)</label><input id="authReg" placeholder="JAMB / school number"></div>
    <div class="field"><label>Email address</label><input id="authEmail" type="email" placeholder="you@example.com"></div>
    <div class="field"><label>Password</label><input id="authPassword" type="password" placeholder="At least 6 characters"></div>
  </div>
  <div class="rowbtn"><button class="btn" id="authSignIn">Sign in</button><button class="btn alt" id="authSignUp">Create account</button><button class="btn danger hidden" id="authSignOut">Sign out</button></div>
`;
document.querySelector("main.wrap").insertBefore(authBox, document.querySelector(".tabs"));
function status(message) { $("authStatus").textContent = message; }
function showAccount(user, role) {
  currentUser = user;
  isAdmin = role === "admin";
  if (user) {
    status("Signed in as " + user.email + (isAdmin ? " · Administrator" : " · Student"));
    $("authSignIn").classList.add("hidden");
    $("authSignUp").classList.add("hidden");
    $("authSignOut").classList.remove("hidden");
    $("studentName").value = $("authName").value || user.user_metadata?.full_name || $("studentName").value;
    $("studentId").value = $("authReg").value || user.user_metadata?.registration_number || $("studentId").value;
    document.querySelector('[data-tab="admin"]').classList.toggle("hidden", !isAdmin);
    if (!isAdmin && document.getElementById("admin").classList.contains("active")) document.querySelector('[data-tab="student"]').click();
  } else {
    status("Sign in or create an account to access shared exams.");
    $("authSignIn").classList.remove("hidden");
    $("authSignUp").classList.remove("hidden");
    $("authSignOut").classList.add("hidden");
    document.querySelector('[data-tab="admin"]').classList.add("hidden");
  }
}
async function loadProfile(user) {
  const { data, error } = await supabase.from("profiles").select("full_name,registration_number,role").eq("id", user.id).maybeSingle();
  if (error) throw error;
  if (data) {
    $("authName").value = data.full_name || "";
    $("authReg").value = data.registration_number || "";
    $("studentName").value = data.full_name || "";
    $("studentId").value = data.registration_number || "";
  }
  showAccount(user, data?.role || "student");
}
$("authSignUp").onclick = async () => {
  const full_name = $("authName").value.trim();
  const email = $("authEmail").value.trim();
  const password = $("authPassword").value;
  if (!full_name || !email || password.length < 6) return alert("Enter your full name, email and a password of at least 6 characters.");
  status("Creating your account…");
  const { data, error } = await supabase.auth.signUp({ email, password, options: { data: { full_name, registration_number: $("authReg").value.trim() } } });
  if (error) return status(error.message);
  if (!data.session) return status("Account created. Check your email to confirm it, then sign in here.");
  await loadProfile(data.user);
  status("Account created and signed in.");
};
$("authSignIn").onclick = async () => {
  const { data, error } = await supabase.auth.signInWithPassword({ email: $("authEmail").value.trim(), password: $("authPassword").value });
  if (error) return status(error.message);
  try { await loadProfile(data.user); await loadSharedTests(); } catch (e) { status(e.message); }
};
$("authSignOut").onclick = async () => { await supabase.auth.signOut(); showAccount(null); $("testList").textContent = "Sign in to view shared tests."; };
async function loadSharedTests() {
  if (!currentUser) return;
  status("Loading shared exam questions…");
  const { data: exams, error: examError } = await supabase.from("exams").select("*").order("created_at", { ascending: false });
  if (examError) throw examError;
  const { data: questions, error: qError } = await supabase.from("student_questions").select("*");
  if (qError) throw qError;
  remoteExamCache = exams || [];
  window.testMap = {};
  for (const exam of remoteExamCache) {
    const qs = (questions || []).filter(q => q.exam_id === exam.id).sort((a,b) => a.position-b.position);
    if (!qs.length) continue;
    const mapped = qs.map(q => ({ id:q.id, question:q.question_text, options:q.options, remoteExamId:exam.id }));
    window.testMap[exam.title] = mapped;
    mapped.forEach(q => q.title = exam.title);
  }
  $("findTests").onclick = () => {
    const board = $("board").value, category = $("category").value, subject = $("subject").value;
    const matches = remoteExamCache.filter(e => e.board===board && e.category===category && e.subject===subject && (isAdmin || e.published));
    const map = {};
    for (const exam of matches) {
      const qs = window.testMap[exam.title];
      if (qs?.length) map[exam.title] = qs;
    }
    const keys = Object.keys(map);
    $("testHint").textContent = keys.length + " shared test(s) found";
    $("testList").className = keys.length ? "card" : "card empty";
    $("testList").innerHTML = keys.length ? keys.map(k => '<div class="examrow"><div><h3>'+k+'</h3><span class="muted">'+map[k].length+' shared question(s)</span></div><button class="btn" onclick="startTest('+JSON.stringify(k).replace(/"/g,"&quot;")+')">Start test</button></div>').join("") : "No published questions found for this selection yet.";
    window.testMap = map;
  };
  status("Connected. Shared questions are ready.");
}
window.submitTimelessAttempt = async (examId, answers) => {
  const { data, error } = await supabase.rpc("submit_timeless_attempt", { p_exam_id: examId, p_answers: answers });
  if (error) throw error;
  return data;
};
$("addQ").onclick = async () => {
  if (!isAdmin) return alert("Only the TIMELESS PREP administrator can add questions.");
  const question = $("aQuestion").value.trim();
  const options = [0,1,2,3].map(i => $("a"+i).value.trim());
  const title = $("aTitle").value.trim();
  if (!question || options.some(x => !x) || !title) return alert("Enter the test title, question and all four options.");
  const fields = { board:$("aBoard").value, category:$("aCategory").value, subject:$("aSubject").value, title };
  let { data: exam, error } = await supabase.from("exams").select("id").match(fields).limit(1).maybeSingle();
  if (error) return alert(error.message);
  if (!exam) {
    const created = await supabase.from("exams").insert({ ...fields, duration_minutes:Math.max(1,Number($("aDuration").value)||30), published:true }).select("id").single();
    if (created.error) return alert(created.error.message);
    exam = created.data;
  }
  const inserted = await supabase.from("questions").insert({ exam_id:exam.id, question_text:question, options, correct_index:Number($("aCorrect").value), position:Date.now() });
  if (inserted.error) return alert(inserted.error.message);
  $("aQuestion").value = ""; [0,1,2,3].forEach(i => $("a"+i).value = "");
  alert("Question saved to the shared TIMELESS PREP database.");
  await loadSharedTests();
};
supabase.auth.onAuthStateChange(async (_event, session) => {
  if (!session?.user) { showAccount(null); return; }
  try { await loadProfile(session.user); await loadSharedTests(); } catch (e) { status(e.message); }
});
const { data: { session } } = await supabase.auth.getSession();
if (session?.user) { try { await loadProfile(session.user); await loadSharedTests(); } catch (e) { status(e.message); } }
else showAccount(null);
