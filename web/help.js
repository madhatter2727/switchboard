// How to use Switchboard — bundled offline guide (plain English, current build).
(function(){
const T=s=>'<div class="trythis"><b>Try this</b>'+s+'</div>';
const HELP=[
{id:'what',title:'What Switchboard is',html:
'<p>Switchboard is a chat app on this Mac. You type a question (or talk), and an AI <b>model</b> writes a reply. A model is the “brain” that writes those replies. Each model is a file on this Mac, and it runs here — not in a faraway data center.</p>'+
'<p>Your chats stay on this Mac. Nothing goes to the internet during ordinary chat.</p><p>Switchboard always knows today\'s date, the day of the week, and the local time from this Mac — including in Talk mode and when Search the web is on. Models use that clock for questions about today, tomorrow, or this week.</p>'+
'<p>The one regular exception is the web. If you turn on <b>Search the web</b>, or if you ask about the news or to look something up, the words of that question go to DuckDuckGo (a search site) so Switchboard can read results. You will see those pages listed as <b>Sources</b>. No account is needed, and Switchboard only reads pages — it never changes a website.</p>'+
T('Open Switchboard and look at the left side. Your saved chats are at the top, and the list of models is underneath.')},
{id:'auto',title:'Auto, or pick a model yourself',html:
'<p><b>Auto</b> means Switchboard chooses a model for you. On the first message of a chat it picks one, and it keeps using that model until you choose another one, or Auto again. The reply will say something like “Auto picked Raptor 0.7.” You can pick another model, or Auto again, any time. The conversation stays.</p>'+
'<p>In short, Auto works like this:</p><ul>'+
'<li>A picture attached → a model that can see pictures (usually LFM3-VL first).</li>'+
'<li>A 3D scene (“make a 3D scene of…”) → the 3D Coder.</li>'+
'<li>Code or “build an app” → Bonsai 9B.</li>'+
'<li>A short list, short note, or short document from what you typed → Bonsai 4B (a small, fast model with tools). If you say “doc” or “document,” it saves a Word file (.docx) that Pages can open, unless you asked for plain text.</li>'+
'<li>A longer report, something that needs web research, a summary of your files, or analysis → the newest Raptor, with tools. Files, calendar, reminders, or making a spreadsheet, PDF, or slideshow also go to Raptor.</li>'+

'<li>News, “look up,” “this week,” weather, or a web link → the newest Raptor, with web search.</li>'+
'<li>A short, plain hello with no files → sometimes Apple’s built-in model.</li>'+
'<li>Anything else → Bonsai 4B, the usual quick-chat pick.</li>'+
'</ul>'+
'<p>You can also skip Auto and click a model on the left, or the model button just above the message box, to pick it yourself. It may take a moment to wake up. A green light means it’s ready; yellow means it’s still starting. To go back to Auto, click <b>Auto (recommended)</b> — in that button’s list, or on the left — and the top of the window will switch back to Auto for this chat. The messages you already have stay.</p>'+
T('Click <b>New chat</b> and leave Auto selected. Type a short hello and send it. The reply will name the model Auto picked. To use a different model in that same chat, click the model button above the message box.')},
{id:'changemodel',title:'Change the model any time',html:
'<p>You can change the model any time in a chat you already have. Click the model button just above the message box, or click a model in the list on the left. <b>Auto</b> is there too, in that button’s list and on the left.</p>'+
'<p>The chat keeps the whole conversation, so the next reply can see everything above. Each reply says which model answered: “Answered by …” when you picked the model, or “Auto picked …” when Auto chose it.</p>'+
T('In a chat that already has a reply, click the model button above the message box and pick another model, or Auto. Send a short follow-up. The earlier messages stay, and the new reply names who answered.')},
{id:'models',title:'The models, in plain words',html:
'<p>Here are the models you can pick, and what each one is good at. <b>Tools</b> means the model can do things on your Mac (find a file, make a PDF, add a reminder) instead of only chatting. That is what <b>Agent mode</b> turns on. Models marked “chat only” can only write replies.</p>'+
'<table><thead><tr><th>Model</th><th>Good for</th><th>Sees pictures?</th><th>Tools?</th></tr></thead><tbody>'+
'<tr><td><b>Auto</b></td><td>Switchboard picks for you (see the Auto section above). This is not itself a model.</td><td>—</td><td>—</td></tr>'+
'<tr><td><b>Bonsai 4B</b></td><td>Everyday quick chat. Auto’s usual pick.</td><td>Yes</td><td>Yes, when Agent mode is on</td></tr>'+
'<tr><td><b>Bonsai 9B</b></td><td>Writing or fixing code. Auto’s coding pick.</td><td>Yes</td><td>Yes, when Agent mode is on</td></tr>'+
'<tr><td><b>LFM3-VL</b></td><td>Looking at pictures. Auto’s first choice when you attach a photo.</td><td>Yes</td><td>Chat only</td></tr>'+
'<tr><td><b>LFM3 1.7B</b></td><td>Long documents, and questions about a file Switchboard has already read.</td><td>No</td><td>Chat only</td></tr>'+
'<tr><td><b>3D Coder</b></td><td>A 3D scene you can preview in the chat.</td><td>No</td><td>Chat only</td></tr>'+
'<tr><td><b>Apple</b></td><td>Short, plain chat using Apple’s built-in model. Auto uses it only for small talk.</td><td>No</td><td>Chat only</td></tr>'+
'<tr><td><b>Raptor 0.7</b></td><td>Files, calendar, reminders, and looking things up on the web. Auto’s pick for those jobs.</td><td>No</td><td>Yes (this is Auto’s usual tools pick)</td></tr>'+
'<tr><td><b>Raptor 0.6</b></td><td>The previous Raptor. You can pick it yourself. Auto uses it only if 0.7 is missing.</td><td>No</td><td>Yes</td></tr>'+
'<tr><td><b>Qwen 3.5 9B</b></td><td>A stronger all-rounder you pick yourself. Auto never picks it.</td><td>Yes</td><td>Yes, when Agent mode is on</td></tr>'+
'<tr><td><b>Gemma 4 26B (Big Brain)</b></td><td>The biggest brain on this Mac — longer or harder questions. You pick it yourself; Auto never picks it. The first answer after it wakes up is slower, and it uses more memory.</td><td>Yes</td><td>Yes, but Agent mode starts off. It turns on by itself if you ask about files, the calendar, or the web — or you can turn it on at the top of the window.</td></tr>'+
'</tbody></table>'+
T('Look at the Models list on the left and click one (for example Bonsai 4B). Wait until the light turns green, then type a short question.')},
{id:'message',title:'The message box',html:
'<p>Type at the bottom of the window. Press <b>Enter</b> to send, or <b>Shift+Enter</b> for a new line. While a reply is being written, a <b>Stop</b> button appears if you want to cancel it.</p>'+
'<p>The model button just above the box shows <b>Auto</b>, or the model that will answer next. Click it to switch. The conversation stays, and the next reply can see everything above.</p>'+
'<p>Add a file or a picture with the paperclip button, by pasting (Cmd+V), or by dragging it into the window. Each one shows as a small chip you can remove with ×.</p>'+
'<p>The camera button is for asking about a photo. The mic and Talk buttons are covered in the next sections.</p>'+
T('Click in the box that says “Ask anything…”. Type a short sentence, press Shift+Enter to add a second line, then press Enter to send — or delete it if you were only practising.')},
{id:'typd',title:'Talking instead of typing (Typd)',html:
'<p>The round <b>mic</b> button next to the message box starts <b>Typd</b>, the dictation app already on this Mac. Switchboard focuses the box and taps Typd’s key (Right Command, unless you changed it in Typd’s settings). Your words appear in the box. Nothing is sent until you press <b>Send</b>.</p>'+
'<p>Click the mic again, or press Esc, to stop. There is no time limit.</p>'+
'<p>The <b>Record</b> button in Notes works the same way: Typd types into the new note, and Stop ends it and saves. After you press Stop, Switchboard waits a moment for the words to appear before it decides nothing was typed.</p>'+
'<p>Talk mode (the next section) is different — it does not use Typd.</p>'+
'<p>If Typd does not start, check System Settings → Privacy &amp; Security. Typd needs Microphone, Accessibility, and Input Monitoring. Switchboard needs Accessibility so it can press Typd’s key for you.</p>'+
T('Click the round mic next to the message box, say a short sentence, click the mic again, and read the words in the box before you press Send.')},
{id:'notes',title:'Notes',html:
'<p>The <b>Notes</b> button (just under New chat) opens Switchboard’s own notes. They stay on this Mac, and they are separate from the Bark Voice Notes app.</p>'+
'<p>Click <b>New note</b> at the top to start a blank note, type it, and press <b>Save</b>. After you save, the editor goes blank, ready for the next note, and the saved note appears in the list on the left. Click a saved note to open it and edit it; Save updates that note (it does not make a second copy) and then clears the editor again. If you have typed or changed anything that is not saved, clicking New note (or another note) asks “Save this note first?” — Save, Don’t save, or Cancel. If the open note is unchanged, it does not ask.</p>'+
'<p>Or press <b>Record</b>, talk, then press <b>Stop</b>. Typd writes your words into the note. The title is the first few words; you can change it. Newest notes appear first. The search box finds words in titles and text. Click a note to edit it, then press Save.</p>'+
'<p><b>Open file</b> and <b>Show in Finder</b> open the readable copy of that note. <b>Delete</b> always asks first.</p>'+
'<p>At the bottom you can <b>Ask about my notes</b> — for example, “what do I need to buy?” Switchboard answers from your notes only, and it names the note it used.</p>'+
T('Click Notes, then New note. Type a short shopping line, press Save, and check that the editor goes blank and the note appears once in the list. Type another and Save again. Click a saved note to edit it, press Save, and check it updates rather than appearing twice. You can delete the test notes afterwards; it will ask first.')},
{id:'readaloud',title:'Read aloud',html:
'<p>Each reply has a <b>Read aloud</b> button (a speaker). Click it and Switchboard speaks the reply on this Mac. Click again to stop. Code in the reply is skipped.</p>'+
'<p>Open <b>Settings</b> (the gear at the top right) and scroll to Read aloud to pick a voice and a speed. There are 28 English voices already on this Mac (nothing is downloaded), and a <b>Play sample</b> button lets you hear one before you choose. Speeds run from 1× (normal) to 2× (faster).</p>'+
'<p>The first time you use Read aloud, it may take a moment for the voice to start. After that it stays ready for a while.</p>'+
T('After any reply, click Read aloud. Then open Settings, try a different voice with Play sample, and try a faster speed if you like.')},
{id:'talk',title:'Talk mode',html:
'<p>The <b>Talk</b> button starts a hands-free spoken conversation: you talk, Switchboard listens, then it answers out loud with the Read aloud voice. It uses the Mac’s own speech recognizer, so nothing is sent to the internet. Talk mode does not use Typd.</p>'+
'<p>A bar under the chat shows whether Switchboard is <b>Listening</b>, <b>Thinking</b>, or <b>Speaking</b>. While you talk, your words appear in that bar and in a preview just above the message box, so you can see that it is hearing you.</p>'+
'<p>When you pause, Switchboard waits about <b>2 seconds</b> of quiet before it starts answering. The wait restarts if you say another word, or make a sound like “um.” If it jumps in too soon, open Settings → Talk mode and turn on <b>Patient</b>. That lengthens the wait to about <b>3.5 seconds</b>. The choice is remembered, including in a new chat.</p>'+
'<p>Little fillers (“um,” “uh,” “er,” and “like” when it is just a filler) are taken out before the message is sent, and self-corrections like “a grocery list, no, a Thanksgiving list” become the corrected words. You will see those cleaned words as your message in the chat.</p>'+
'<p>Say <b>“stop”</b>, or click <b>Stop talking</b>, to end Talk mode. If listening does not start, the bar will say so; click Stop talking, then Talk again.</p>'+
T('Click Talk, say a short question, then pause. Wait for the spoken answer. If it cuts you off, turn on Patient in Settings and try again. Say “stop” when you are done.')},
{id:'web',title:'Search the web, and Sources',html:
'<p>Turn on <b>Search the web</b> at the top of the window when you want a model to look something up before it answers. You can also just ask Auto about the news, the weather, “this week,” or “look up…,” or paste a link — Auto will send that chat to Raptor and use the web.</p>'+
'<p>The words of the question go to DuckDuckGo. Switchboard may then read a page to get the details. It only reads; it never changes a website, and you will not see an Approve card for this. When the question is about today or this week, the model uses this Mac’s clock, not an old date from a page.</p>'+
'<p>The reply lists <b>Sources</b> — the pages it used. Click a source to open it in your browser.</p>'+
'<p>This is the main time something leaves your Mac. Ordinary chat without a web lookup stays here.</p>'+
T('Click New chat, turn on Search the web, and ask “What’s the weather in Brooklyn today?” The reply should list Sources you can click.')},
{id:'photos',title:'Photos and Photo Reader',html:
'<p>Add a photo with the <b>camera</b> button, the paperclip, paste, or drag and drop, then ask about it (“What’s in this picture?” or “Read this label”).</p>'+
'<p>Auto picks a model that can see pictures, in this order: <b>LFM3-VL</b> first, then Bonsai 4B, then Bonsai 9B. If the first one fails, Auto tries the next. Pictures are sent again with your follow-up questions in the same chat. Your original photo is never changed.</p>'+
'<p><b>Photo Reader</b> is a last resort, used only if none of those models can see the picture. If Photo Reader is not running either, you will get a plain message — not a dead end.</p>'+
T('Click the camera button (or paste a photo), type “What’s in this picture?”, and send.')},
{id:'files',title:'Reading files',html:
'<p>You can attach a file and ask about it, or ask Auto to find and read one in your home folder. Switchboard can read:</p><ul>'+
'<li>PDFs (the text inside the file)</li>'+
'<li>Word documents</li>'+
'<li>Excel spreadsheets (.xlsx) and CSV files (a simple table saved as text)</li>'+
'<li>PowerPoint slideshows (.pptx)</li>'+
'<li>Keynote (.key) and Numbers (.numbers). If you ask it to read a .key, it reads that Keynote file — not a PowerPoint with the same name. If Keynote cannot be used (for example a permission is off), it will say so clearly. Switchboard can make a PowerPoint that Keynote opens; it does not write a native .key file, and it will tell you if you asked for one.</li>'+
'<li>Plain text and many other documents</li>'+
'</ul>'+
'<p>A <b>scanned</b> PDF is a picture of a page, with no text you can select. For those, attach the PDF and click <b>Read pages</b> on its chip. Switchboard looks at each page and writes the words down. You can Stop and pick up later, then ask questions in the same chat.</p>'+
'<p>The first time Switchboard reads a Keynote or Numbers file, that app may open a Welcome window. Open Keynote and Numbers once yourself, click Continue, and click Allow if macOS asks. After that, those reads should work.</p>'+
'<p>A Pages document cannot be read directly. Export it to PDF or Word first, then attach that file.</p>'+
T('Click the paperclip, attach a PDF from your Desktop, and ask “What is this about?” For a scanned PDF, click Read pages on the chip first.')},
{id:'make',title:'Making and changing things',html:
'<p>With a model that can use <b>tools</b> (and <b>Agent mode</b> on — Auto turns this on for files, calendar, and reminders), you can ask Switchboard to:</p><ul>'+
'<li>Make a document (a Word .docx that Pages can open, unless you asked for plain text), a spreadsheet (opens in Numbers or Excel), a PDF, or a slideshow (a PowerPoint .pptx that Keynote or PowerPoint can open, with every slide and bullet you asked for)</li>'+
'<li>Add a reminder or a calendar event. The Approve card says exactly which Reminders list will be used, and whether a new list will be created. If something cannot be added, you will see a clear message and nothing is saved. Undo removes a reminder or a calendar event you just added.</li>'+
'<li>Move or rename a file, or move something to the Trash</li>'+
'</ul>'+
'<p>You will usually see an <b>Approve</b> / <b>Deny</b> card first, with a short preview of the plan. Read it, then choose. <b>Auto approve</b> (at the top of the window) lets edits go through without asking. Moving something to the Trash still asks every time.</p>'+
'<p>If you give only a name, like “Grocery list,” the new file is saved on your Desktop. Switchboard will not overwrite a file that already exists.</p>'+
T('In a New chat with Auto, type “Make a PDF packing list for a weekend trip and put it on my Desktop.” Read the Approve card, then click Approve or Deny.')},
{id:'openundo',title:'Undo, Open in Finder, and Edit',html:
'<p>When Switchboard creates something, the reply is the answer itself (for example, the list). Under that answer is a small row of buttons: <b>Undo</b>, <b>Open in Finder</b> (for files), <b>Open in Reminders</b> or <b>Open in Calendar</b> when that is what was added, and <b>Edit</b> (for files). Edit opens the content right under the reply so you can change it and save. There is no second “created item” box.</p>'+
'<p>A reminder is not a file, so you get <b>Open in Reminders</b> instead of Open in Finder, and there is no Edit button for a reminder. That button opens the Reminders app (and shows that reminder when it can).</p>'+
'<p>A calendar event is not a file either, so you get <b>Undo</b> and <b>Open in Calendar</b>. Undo removes that event. If it cannot find the exact event it added, you will see a clear message and the calendar is left as it is — another event with the same title and time is not removed. You can delete it in the Calendar app. Open in Calendar opens the Calendar app.</p>'+
'<p>You can also type <b>undo</b> in the chat, choose <b>Edit → Undo Last Action</b>, or use Undo in the Switchboard menu-bar icon. A file that was just created is moved to the Trash (it is not gone forever). A reminder or calendar event you just added is removed. If Undo cannot find a calendar event, Switchboard says so and does not pretend it worked.</p>'+
T('After you Approve a test file, click Edit to change a line and Save, or click Open in Finder to see the file. Type “undo” (or press Undo under the reply) to put it in the Trash.')},
{id:'safefolders',title:'Safe folders',html:
'<p>Switchboard can only work with files in your <b>home folder</b> — the folder that belongs to you, including Desktop, Documents, Downloads, and the other folders inside it.</p>'+
'<p>It will refuse the Library folder, hidden files, system files, and anything outside your home folder. It will also refuse to put your whole home folder in the Trash.</p>'+
T('Ask Auto to find a file you know is on your Desktop. If you ever ask it to go outside your home folder, it will say no.')},
{id:'chats',title:'Saved chats',html:
'<p>Every chat is saved on this Mac, under <b>Your chats</b> on the left. You can click one to reopen it, or rename it. Deleting a chat moves it to the Trash. <b>Delete all chats</b> also goes to the Trash, and it asks first.</p>'+
'<p><b>New chat</b> starts a fresh conversation. In a chat you already have, the model button above the message box, or the list on the left, changes the model or returns to Auto. The messages stay.</p>'+
T('Look under Your chats on the left. Click an old chat to reopen it, or click New chat to start a fresh one.')},
{id:'searchfiles',title:'Search my files',html:
'<p>The <b>Search my files</b> button lets you pick folders and search them in plain English (by meaning and by exact words). Files stay where they are; nothing is copied or moved.</p>'+
'<p>Click <b>Add folder</b> to choose a folder. If you already added folders in the One Space app, they can be offered here as “From One Space.” <b>Refresh</b> re-reads new or changed files. You can also ask a question about the results.</p>'+
T('Click Search my files, add a folder you use (or one offered from One Space), and type a word you know is in a file there.')},
{id:'scenes',title:'3D scenes',html:
'<p>If you ask to “make a 3D scene” of something, Auto sends the request to the <b>3D Coder</b>. The scene appears in the chat; you can drag to look around. If it crashes, Switchboard tries to fix it, and a <b>Fix it</b> button is there if you still need it.</p>'+
'<p>A <b>Think harder</b> switch (slower) shows up in the top bar when this model is in use. It is off by default.</p>'+
T('Click New chat and type “make a 3D scene of a small island with a lighthouse.” Auto should pick the 3D Coder, and a preview should appear in the chat.')},
{id:'problems',title:'When something goes wrong',html:
'<p><b>Permissions.</b> If the mic, Talk, the calendar, reminders, or Typd does not work, open System Settings → <b>Privacy &amp; Security</b> and allow Switchboard (and Typd, if you use it) where needed:</p><ul>'+
'<li>Microphone, Speech Recognition, Accessibility, and Input Monitoring (for talking and Typd)</li>'+
'<li>Calendars and Reminders (for events and to-do items)</li>'+
'<li>Automation, if macOS asks Switchboard to control Keynote, Numbers, or Pages</li>'+
'</ul>'+
'<p><b>Keynote or Numbers the first time.</b> If a Welcome window appears, click Continue, then Allow if macOS asks. You only need to do this once for each app.</p>'+
'<p><b>A slow first answer.</b> The first reply after a model wakes up can take a while (the light is yellow while it starts). Later replies in the same chat are usually faster. Big Brain and Read aloud also need a moment the first time.</p>'+
'<p><b>Restart.</b> Choose Switchboard → Quit Switchboard, then open Switchboard again from Applications (or from the menu-bar icon). Your saved chats are kept.</p>'+
T('If a model stays yellow for a long time, click Refresh list on the left, or Quit Switchboard and open it again.')}
];

function el(id){return document.getElementById(id)}
function renderHelp(){
  const toc=el('helpToc'), art=el('helpArticle');
  if(!toc||!art||art.dataset.ready)return;
  toc.innerHTML=HELP.map(s=>'<a href="#h-'+s.id+'" data-id="'+s.id+'">'+s.title+'</a>').join('');
  art.innerHTML=HELP.map(s=>'<section id="h-'+s.id+'"><h3>'+s.title+'</h3>'+s.html+'</section>').join('')+
    '<p id="helpEmpty" class="helpempty" hidden>No matching topics. Try another word, or clear the search box.</p>';
  art.dataset.ready='1';
  toc.querySelectorAll('a').forEach(a=>a.addEventListener('click',e=>{
    e.preventDefault();
    const t=el('h-'+a.dataset.id); if(!t||t.classList.contains('miss'))return;
    markToc(a.dataset.id);
    t.scrollIntoView({behavior:'smooth',block:'start'});
  }));
  art.addEventListener('scroll',()=>{
    const ids=HELP.map(s=>s.id);
    let cur=ids[0];
    for(const id of ids){const s=el('h-'+id); if(!s||s.classList.contains('miss'))continue;
      if(s.getBoundingClientRect().top-art.getBoundingClientRect().top<80)cur=id}
    markToc(cur);
  },{passive:true});
}
function markToc(id){
  const toc=el('helpToc'); if(!toc)return;
  toc.querySelectorAll('a').forEach(a=>a.classList.toggle('on',a.dataset.id===id));
}
function filterHelp(q){
  q=(q||'').trim().toLowerCase();
  let n=0;
  HELP.forEach(s=>{
    const hay=(s.title+' '+s.html.replace(/<[^>]+>/g,' ')).toLowerCase();
    const hit=!q||hay.includes(q);
    const sec=el('h-'+s.id); if(sec)sec.classList.toggle('miss',!hit);
    const a=document.querySelector('#helpToc a[data-id="'+s.id+'"]'); if(a)a.classList.toggle('miss',!hit);
    if(hit)n++;
  });
  const empty=el('helpEmpty'); if(empty)empty.hidden=n>0;
}
function openHelp(){
  renderHelp();
  const h=el('help'); if(!h)return;
  h.hidden=false;
  const art=el('helpArticle'); if(art)art.scrollTop=0;
  const q=el('helpQ'); if(q){q.value='';filterHelp('');q.focus()}
  markToc(HELP[0].id);
}
function closeHelp(){const h=el('help'); if(h)h.hidden=true}
window.__openHelp=openHelp;
window.__closeHelp=closeHelp;

function bootHelp(){
  renderHelp();
  const btn=el('helpBtn'), close=el('helpClose'), q=el('helpQ'), h=el('help');
  if(btn)btn.addEventListener('click',openHelp);
  if(close)close.addEventListener('click',closeHelp);
  if(q)q.addEventListener('input',()=>filterHelp(q.value));
  if(h)h.addEventListener('click',e=>{if(e.target===h)closeHelp()});
  document.addEventListener('keydown',e=>{
    if(e.key==='Escape'&&h&&!h.hidden){e.preventDefault();closeHelp()}
  });
}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',bootHelp);
else bootHelp();

const _stHelp=window.__selftest;
window.__selftest=async(m,e,x)=>{
  if(m!=='m13help')return _stHelp(m,e,x);
  await boot;
  const sleep=ms=>new Promise(r=>setTimeout(r,ms));
  const out={};
  const btn=el('helpBtn');
  out.btn=!!btn && getComputedStyle(btn).display!=='none';
  out.btnText=((btn&&btn.innerText)||'').replace(/\s+/g,' ').trim();
  if(btn)btn.click(); else openHelp();
  await sleep(250);
  const pane=el('help');
  out.open=!!pane&&!pane.hidden;
  const ids=HELP.map(s=>s.id);
  out.ids=ids;
  out.missing=ids.filter(id=>!el('h-'+id));
  out.allSections=out.missing.length===0;
  out.sectionTitles=ids.map(id=>{const s=el('h-'+id);return s?((s.querySelector('h3')||{}).textContent||''):''});
  out.tryCount=document.querySelectorAll('#helpArticle .trythis').length;
  out.hasTry=out.tryCount>=ids.length;
  const art=el('helpArticle');
  if(art)art.scrollTop=0;
  const toc=document.querySelector('#helpToc a[data-id="talk"]');
  if(toc)toc.click();
  await sleep(400);
  out.tocScrolled=!!(art&&art.scrollTop>40);
  out.tocOn=!!(toc&&toc.classList.contains('on'));
  const box=el('helpQ');
  if(box){box.value='Right Command';box.dispatchEvent(new Event('input'))}
  await sleep(50);
  const typd=el('h-typd'), talk=el('h-talk');
  out.searchVisible=document.querySelectorAll('#helpArticle section:not(.miss)').length;
  out.searchHit=!!(typd&&!typd.classList.contains('miss')&&talk&&talk.classList.contains('miss')&&out.searchVisible===1);
  if(box){box.value='';box.dispatchEvent(new Event('input'))}
  await sleep(50);
  out.searchCleared=document.querySelectorAll('#helpArticle section.miss').length===0;
  const text=(el('helpArticle')&&el('helpArticle').innerText)||'';
  out.noStep4=!/mid-chat|step 4|switch models? (in|during) (this|the) chat/i.test(text);
  out.hasBigBrain=/Big Brain/i.test(text);
  out.hasPatient=/Patient/i.test(text)&&/3\.5/i.test(text);
  out.hasReadPages=/Read pages/.test(text);
  if(art)art.scrollTop=0;
  markToc('what');
  window.__snapReq='help';
  await sleep(900);
  out.ok=!!(out.btn&&out.open&&out.allSections&&out.tocScrolled&&out.searchHit&&out.searchCleared&&out.noStep4&&out.hasTry&&out.hasBigBrain&&out.hasPatient&&out.hasReadPages);
  return JSON.stringify(out,null,1);
};
})();
