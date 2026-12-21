let thinkingRow = null;
let agedBubbles = [];
let htmlRef = null;
let busy = false;
let promptCounter = 0;
let promptItems = [];
let currentTheme = 'Dark';

function sendToMatlab(payload) {
  if (!htmlRef) return;
  payload.nonce = Date.now() + Math.random();
  htmlRef.Data = payload;
}

function setBusy(value) {
  busy = value;
  const input = document.getElementById('prompt-input');
  const button = document.getElementById('send-button');
  if (input) input.disabled = value;
  if (button) button.disabled = value;
}

function setStatus(state, text) {
  const pill = document.getElementById('status-pill');
  const label = document.getElementById('status-text');
  if (!pill || !label) return;
  pill.className = state || 'ready';
  label.textContent = text || 'Ready';
}

function applyTheme(value, notifyMatlab) {
  currentTheme = value === 'Light' ? 'Light' : 'Dark';
  document.body.className = currentTheme === 'Light' ? 'light' : '';
  if (notifyMatlab) sendToMatlab({ type: 'themeChanged', value: currentTheme });
}

function autoResizeInput() {
  const input = document.getElementById('prompt-input');
  if (!input) return;
  input.style.height = 'auto';
  input.style.height = Math.min(input.scrollHeight, 120) + 'px';
}

function submitPrompt() {
  const input = document.getElementById('prompt-input');
  if (!input || !htmlRef || busy) return;
  const text = input.value.trim();
  if (!text) return;
  input.value = '';
  autoResizeInput();
  setBusy(true);
  sendToMatlab({ type: 'submitPrompt', text: text });
}

function scrollBottom() {
  const container = document.getElementById('chat-container');
  container.scrollTop = container.scrollHeight;
}

function hideEmptyState() {
  const empty = document.getElementById('empty-state');
  const shell = document.getElementById('chat-shell');
  if (empty) empty.style.display = 'none';
  if (shell) shell.classList.add('has-messages');
}

function updateBubbleAges() {
  const total = agedBubbles.length;
  if (total === 0) return;
  for (let i = 0; i < total; i++) {
    const bubble = agedBubbles[i];
    const distanceFromNewest = total - 1 - i;
    const age = total === 1 ? 0 : distanceFromNewest / Math.max(total - 1, 1);
    bubble.style.setProperty('--age', age.toFixed(3));
  }
}

function escapeHtml(value) {
  return String(value || '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#039;');
}

function formatInlineMarkdown(line) {
  let safe = escapeHtml(line);
  safe = safe.replace(/`([^`]+)`/g, '<code>$1</code>');
  safe = safe.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
  return safe;
}

function formatMessageText(text) {
  const raw = String(text || '');
  const lines = raw.split(/\r?\n/);
  let html = '';
  let listStack = [];
  let paragraph = [];
  let inCodeBlock = false;
  let codeLines = [];

  function flushParagraph() {
    if (paragraph.length > 0) {
      html += '<p>' + paragraph.join('<br>') + '</p>';
      paragraph = [];
    }
  }

  function flushCodeBlock() {
    if (codeLines.length > 0) {
      html += '<pre><code>' + escapeHtml(codeLines.join('\n')) + '</code></pre>';
      codeLines = [];
    }
  }

  function closeListsTo(level) {
    while (listStack.length > level) {
      html += '</li></ul>';
      listStack.pop();
    }
  }

  function openList(level) {
    html += '<ul class="md-list md-level-' + level + '"><li>';
    listStack.push(level);
  }

  function addListItem(level, content) {
    flushParagraph();

    if (listStack.length === 0) {
      openList(level);
    } else if (level > listStack.length) {
      openList(level);
    } else if (level === listStack.length) {
      html += '</li><li>';
    } else {
      closeListsTo(level);
      html += '</li><li>';
    }

    html += formatInlineMarkdown(content);
  }

  for (let i = 0; i < lines.length; i++) {
    const rawLine = lines[i];
    const trimmed = rawLine.trim();

    if (trimmed.startsWith('```')) {
      if (!inCodeBlock) {
        flushParagraph();
        closeListsTo(0);
        inCodeBlock = true;
        codeLines = [];
      } else {
        flushCodeBlock();
        inCodeBlock = false;
      }
      continue;
    }

    if (inCodeBlock) {
      codeLines.push(rawLine);
      continue;
    }

    const bulletMatch = rawLine.match(/^(\s*)[-*]\s+(.+)$/);
    const numberedMatch = rawLine.match(/^(\s*)\d+[.)]\s+(.+)$/);

    if (bulletMatch || numberedMatch) {
      const match = bulletMatch || numberedMatch;
      const indent = match[1].replace(/\t/g, '    ').length;
      const level = Math.min(Math.floor(indent / 2) + 1, 4);
      addListItem(level, match[2]);
      continue;
    }

    if (trimmed === '') {
      flushParagraph();
      closeListsTo(0);
      continue;
    }

    closeListsTo(0);
    paragraph.push(formatInlineMarkdown(rawLine));
  }

  if (inCodeBlock) {
    flushCodeBlock();
  }

  flushParagraph();
  closeListsTo(0);
  return html;
}

function makeSnippet(text) {
  const clean = String(text || '').replace(/\s+/g, ' ').trim();
  if (clean.length <= 46) return clean;
  return clean.slice(0, 46) + '...';
}

function updatePromptCount() {
  const count = document.getElementById('rail-count');
  if (count) count.textContent = String(promptItems.length);
}

function addPromptNavItem(text, targetId) {
  const list = document.getElementById('prompt-list');
  if (!list) return;
  const empty = list.querySelector('.prompt-empty');
  if (empty) empty.remove();

  const item = document.createElement('button');
  item.className = 'prompt-item';
  item.type = 'button';

  const title = document.createElement('div');
  title.className = 'prompt-item-title';
  title.textContent = makeSnippet(text);

  const meta = document.createElement('div');
  meta.className = 'prompt-item-meta';
  meta.textContent = 'Prompt ' + promptCounter;

  item.appendChild(title);
  item.appendChild(meta);

  item.addEventListener('click', function() {
    const target = document.getElementById(targetId);
    if (!target) return;
    target.scrollIntoView({ behavior: 'smooth', block: 'center' });
    target.classList.add('jump-highlight');
    setTimeout(function() { target.classList.remove('jump-highlight'); }, 1200);
  });

  list.appendChild(item);
  promptItems.push(item);
  updatePromptCount();
}

function getMessageTime() {
  const now = new Date();
  return now.toLocaleTimeString([], {
    hour: 'numeric',
    minute: '2-digit'
  });
}

function copyMessageText(text, button) {
  const value = String(text || '');

  function showCopied() {
    if (!button) return;
    const oldText = button.textContent;
    button.textContent = 'Copied';
    setTimeout(function() {
      button.textContent = oldText;
    }, 1200);
  }

  // older browsers, or when clipboard access is blocked
  function fallbackCopy() {
    const temp = document.createElement('textarea');
    temp.value = value;
    temp.style.position = 'fixed';
    temp.style.opacity = '0';
    document.body.appendChild(temp);
    temp.select();
    document.execCommand('copy');
    temp.remove();
    showCopied();
  }

  if (navigator.clipboard && navigator.clipboard.writeText) {
    navigator.clipboard.writeText(value).then(showCopied).catch(fallbackCopy);
  } else {
    fallbackCopy();
  }
}

// Save the conversation sent by MATLAB as a text file
function downloadText(filename, text) {
  const blob = new Blob([String(text || '')], { type: 'text/plain' });
  const link = document.createElement('a');
  link.href = URL.createObjectURL(blob);
  link.download = filename || 'AI_Tutor_History.txt';
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(function() { URL.revokeObjectURL(link.href); }, 1000);
}

function createMessage(sender, text, variant) {
  hideEmptyState();

  const row = document.createElement('div');
  row.className = 'message-row ' + (sender === 'user' ? 'user-row' : 'ai-row');

  if (sender === 'user' && variant !== 'status') {
    promptCounter = promptCounter + 1;
    row.id = 'prompt-message-' + promptCounter;
  }

  const stack = document.createElement('div');
  stack.className = 'message-stack';

  const avatar = document.createElement('div');
  avatar.className = 'avatar ' + (sender === 'user' ? 'user-avatar' : 'ai-avatar');
  avatar.innerText = sender === 'user' ? 'You' : 'AI';

  const bubble = document.createElement('div');
  bubble.style.setProperty('--age', '0');

  if (variant === 'status') {
    bubble.className = 'bubble status-bubble';
  } else if (variant === 'error') {
    bubble.className = 'bubble error-bubble';
    agedBubbles.push(bubble);
  } else {
    bubble.className = 'bubble ' + (sender === 'user' ? 'user-bubble' : 'ai-bubble');
    agedBubbles.push(bubble);
  }

  if (sender === 'ai') {
    bubble.innerHTML = formatMessageText(text || 'Error: No text received');
  } else {
    bubble.innerText = text || 'Error: No text received';
  }

  const content = document.createElement('div');
  content.className = 'message-content';

  const meta = document.createElement('div');
  meta.className = 'message-meta';

  const timestamp = document.createElement('span');
  timestamp.className = 'message-time';
  timestamp.textContent = getMessageTime();
  meta.appendChild(timestamp);

  if (sender === 'ai' && variant !== 'status') {
    const copyButton = document.createElement('button');
    copyButton.className = 'copy-message-button';
    copyButton.type = 'button';
    copyButton.textContent = 'Copy';
    copyButton.title = 'Copy response';

    copyButton.addEventListener('click', function() {
      copyMessageText(text, copyButton);
    });

    meta.appendChild(copyButton);
  }

  content.appendChild(bubble);
  content.appendChild(meta);

  stack.appendChild(avatar);
  stack.appendChild(content);
  row.appendChild(stack);
  updateBubbleAges();

  if (sender === 'user' && variant !== 'status') {
    addPromptNavItem(text, row.id);
  }

  return { row: row, bubble: bubble };
}

function setThinking(text) {
  hideEmptyState();
  const container = document.getElementById('chat-container');

  if (!thinkingRow) {
    const item = createMessage('ai', '', 'status');
    thinkingRow = item.row;
    thinkingRow.bubble = item.bubble;
    container.appendChild(thinkingRow);
  }

  thinkingRow.bubble.innerHTML = '';
  thinkingRow.bubble.appendChild(document.createTextNode(text || 'Thinking'));

  const dots = document.createElement('span');
  dots.className = 'thinking-dots';
  dots.innerHTML = '<span></span><span></span><span></span>';
  thinkingRow.bubble.appendChild(dots);
  scrollBottom();
}

function removeThinking() {
  if (thinkingRow && thinkingRow.parentNode) {
    thinkingRow.parentNode.removeChild(thinkingRow);
  }
  thinkingRow = null;
}

function resetEmptyState() {
  const container = document.getElementById('chat-container');
  const list = document.getElementById('prompt-list');
  const shell = document.getElementById('chat-shell');

  container.innerHTML = "<div id='empty-state' class='empty-state'><div class='app-title'>MATLAB AI Tutor</div><div class='empty-subtitle'>Ask a MATLAB question to get started.</div></div>";

  if (list) {
    list.innerHTML = "<div class='prompt-empty'>Your submitted prompts will appear here for quick navigation.</div>";
  }

  if (shell) shell.classList.remove('has-messages');

  thinkingRow = null;
  agedBubbles = [];
  promptItems = [];
  promptCounter = 0;
  updatePromptCount();
  setBusy(false);
  setStatus('ready', 'Ready');
}

function setup(htmlComponent) {
  htmlRef = htmlComponent;

  const input = document.getElementById('prompt-input');
  const button = document.getElementById('send-button');
  const railToggle = document.getElementById('rail-toggle');
  const controlsToggle = document.getElementById('controls-toggle');
  const promptRail = document.getElementById('prompt-rail');
  const topbar = document.getElementById('topbar');
  const scrollBottomButton = document.getElementById('scroll-bottom-button');
  const shell = document.getElementById('chat-shell');
  const userId = document.getElementById('top-user-id');
  const promptLength = document.getElementById('top-prompt-length');
  const promptLengthBadge = document.getElementById('prompt-length-badge');
  const themeToggle = document.getElementById('theme-toggle');
  const resetButton = document.getElementById('top-reset');
  const downloadButton = document.getElementById('top-download');

  function animateSendButton() {
    if (!button) return;
    button.classList.remove('send-wave');
    void button.offsetWidth;
    button.classList.add('send-wave');
    setTimeout(function() {
      button.classList.remove('send-wave');
    }, 1150);
  }

  function updateScrollButton() {
    const container = document.getElementById('chat-container');
    if (!container || !scrollBottomButton) return;

    const distanceFromBottom =
      container.scrollHeight - container.scrollTop - container.clientHeight;

    if (distanceFromBottom > 140) {
      scrollBottomButton.classList.add('visible');
    } else {
      scrollBottomButton.classList.remove('visible');
    }
  }

  const chatContainer = document.getElementById('chat-container');

  if (chatContainer) {
    chatContainer.addEventListener('scroll', updateScrollButton);
  }

  if (scrollBottomButton) {
    scrollBottomButton.addEventListener('click', function() {
      scrollBottom();
      scrollBottomButton.classList.remove('visible');
    });
  }

  if (button) button.addEventListener('click', function() {
    if (input && input.value.trim()) {
      animateSendButton();
    }
    submitPrompt();
  });

  // Hover behavior for Prompt History and Controls
  let railHideTimer = null;
  let controlsHideTimer = null;

  function openRail() {
    clearTimeout(railHideTimer);
    shell.classList.add('rail-open');
  }

  function closeRailSoon() {
    clearTimeout(railHideTimer);
    railHideTimer = setTimeout(function() {
      shell.classList.remove('rail-open');
    }, 280);
  }

  function openControls() {
    clearTimeout(controlsHideTimer);
    shell.classList.add('controls-open');
  }

  function closeControlsSoon() {
    clearTimeout(controlsHideTimer);
    controlsHideTimer = setTimeout(function() {
      shell.classList.remove('controls-open');
    }, 280);
  }

  if (railToggle && promptRail && shell) {
    railToggle.addEventListener('click', openRail);
    railToggle.addEventListener('mouseenter', openRail);
    railToggle.addEventListener('mouseleave', closeRailSoon);
    promptRail.addEventListener('mouseenter', openRail);
    promptRail.addEventListener('mouseleave', closeRailSoon);
  }

  if (controlsToggle && topbar && shell) {
    controlsToggle.addEventListener('click', openControls);
    controlsToggle.addEventListener('mouseenter', openControls);
    controlsToggle.addEventListener('mouseleave', closeControlsSoon);
    topbar.addEventListener('mouseenter', openControls);
    topbar.addEventListener('mouseleave', closeControlsSoon);
  }
  // Touch screens have no hover: tapping a button opens its panel,
  // tapping anywhere else closes it
  document.addEventListener('click', function(e) {
    if (!shell) return;
    if (!e.target.closest('#rail-toggle, #prompt-rail')) shell.classList.remove('rail-open');
    if (!e.target.closest('#controls-toggle, #topbar')) shell.classList.remove('controls-open');
  });

  if (userId) userId.addEventListener('input', function() { sendToMatlab({ type: 'userIdChanged', value: userId.value }); });
  if (promptLength) promptLength.addEventListener('change', function() {
    if (promptLengthBadge) promptLengthBadge.textContent = promptLength.value;
    sendToMatlab({ type: 'promptLengthChanged', value: promptLength.value });
  });
  function cyclePromptLength() {
    if (!promptLength || !promptLengthBadge) return;

    const values = ['Short', 'Medium', 'Long'];
    const currentIndex = values.indexOf(promptLength.value);
    const nextValue = values[(currentIndex + 1) % values.length];

    promptLength.value = nextValue;
    promptLengthBadge.textContent = nextValue;

    sendToMatlab({
      type: 'promptLengthChanged',
      value: nextValue
    });
  }
  if (promptLengthBadge) {
    promptLengthBadge.addEventListener('click', function() {
      cyclePromptLength();

      promptLengthBadge.classList.remove('wave');
      void promptLengthBadge.offsetWidth;
      promptLengthBadge.classList.add('wave');

      setTimeout(function() {
        promptLengthBadge.classList.remove('wave');
      }, 450);
    });
  }
  if (themeToggle) themeToggle.addEventListener('click', function() { applyTheme(currentTheme === 'Light' ? 'Dark' : 'Light', true); });
  if (resetButton) resetButton.addEventListener('click', function() { sendToMatlab({ type: 'resetChat' }); });
  if (downloadButton) downloadButton.addEventListener('click', function() { sendToMatlab({ type: 'downloadChat' }); });

  if (input) {
    input.addEventListener('input', autoResizeInput);
    input.addEventListener('keydown', function(e) {
      if (e.key === 'Enter' && !e.shiftKey) {
        e.preventDefault();
        if (input.value.trim()) {
          animateSendButton();
        }
        submitPrompt();
      }
    });
  }

  htmlComponent.addEventListener('DataChanged', function(event) {
    const msg = event.Data || {};
    const container = document.getElementById('chat-container');

    if (msg.type === 'initControls') {
      if (userId && msg.userId !== undefined) userId.value = msg.userId;
      if (promptLength && msg.promptLength !== undefined) promptLength.value = msg.promptLength;
      if (promptLengthBadge && msg.promptLength !== undefined) promptLengthBadge.textContent = msg.promptLength;
      applyTheme(msg.theme || 'Dark', false);
      return;
    }

    if (msg.type === 'status') { setStatus(msg.state || 'ready', msg.text || 'Ready'); return; }
    if (msg.type === 'uiState') { setBusy(!!msg.busy); return; }
    if (msg.type === 'clear') { resetEmptyState(); return; }
    if (msg.type === 'thinking') { setThinking(msg.text); return; }
    if (msg.type === 'download') { downloadText(msg.filename, msg.text); return; }

    if (msg.type === 'message') {
      if (msg.sender === 'ai') {
        removeThinking();
        setBusy(false);
      }
      const variant = msg.variant === 'error' ? 'error' : 'normal';
      const item = createMessage(msg.sender || 'ai', msg.text || 'Error: No text received', variant);
      container.appendChild(item.row);
      scrollBottom();
      return;
    }

    if (msg.text) {
      const item = createMessage(msg.sender || 'ai', msg.text, 'normal');
      container.appendChild(item.row);
      scrollBottom();
    }
  });
}
