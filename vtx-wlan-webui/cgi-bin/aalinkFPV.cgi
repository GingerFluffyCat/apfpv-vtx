#!/usr/bin/haserl
<%in p/common.cgi %>
<%
# API handler: /cgi-bin/aalinkFPV.cgi?action=reboot
ACTION="${FORM_action:-}"
if [ -z "$ACTION" ] && [ -n "$QUERY_STRING" ]; then
  urldecode() { printf '%b' "$(printf '%s' "$1" | sed 's/+/ /g; s/%/\\x/g')"; }
  ACTION="$(printf '%s' "$QUERY_STRING" | tr '&' '\n' | awk -F= '$1=="action"{print $2; exit}')"
  ACTION="$(urldecode "$ACTION")"
fi

if [ "$ACTION" = "reboot" ]; then
  echo "Content-type: application/json"
  echo ""
  echo '{"ok":true,"msg":"rebooting"}'
  (sleep 1; reboot) >/dev/null 2>&1 &
  exit 0
fi
%>

<% page_title="AalinkFPV Control" %>
<%in p/header.cgi %>

<div class="container mt-4">
  <h3>AalinkFPV Control Panel</h3>

  <div data-feature="chan">
	<!-- WLAN Settings -->
	<div class="mb-4">
	  <h5 class="mb-2">Customize Access Point</h5>
	<div class="form-text mb-2 text-muted">
		⚠ Changing the VTX SSID or password also requires reconfiguring the VRX.
	  </div>

	  <div class="d-flex align-items-center flex-wrap">
		<label for="wlanSsid" class="me-2 mb-2">SSID</label>
		<input type="text" id="wlanSsid" class="form-control me-3 mb-2" style="width:200px;" placeholder="MyAalinkFPV">

		<label for="wlanPass" class="me-2 mb-2">Password</label>
		<div class="position-relative me-3 mb-2" style="width:200px;">
		  <input type="password" id="wlanPass" class="form-control" placeholder="********">
		  <button type="button" id="togglePass" class="btn btn-sm btn-outline-secondary position-absolute end-0 top-0 mt-1 me-1" style="padding:2px 6px;">
			👁
		  </button>
		</div>

		<button id="applyWifi" class="btn btn-primary me-2 mb-2">Apply & Restart</button>
		<span id="wifiStatus" class="small ms-2 mb-2"></span>
	  </div>
	</div>

	<!-- Bandwidth selector -->
	<div class="btn-group mb-2 me-3" role="group" aria-label="Bandwidth Mode">
	  <input type="radio" class="btn-check" name="bwMode" id="bw20" value="20" checked>
	  <label class="btn btn-outline-primary" for="bw20">20 MHz</label>

	  <input type="radio" class="btn-check" name="bwMode" id="bw40" value="40">
	  <label class="btn btn-outline-primary" for="bw40">40 MHz</label>

	  <input type="radio" class="btn-check" name="bwMode" id="bw80" value="80">
	  <label class="btn btn-outline-primary" for="bw80">80 MHz</label>
	</div>

	<!-- Channel -->
	<div class="mb-4 d-flex align-items-center">
	  <label for="apChannel" class="me-2">Channel</label>
	<select id="apChannel"
        class="form-select me-2"
        style="min-width: 12rem; flex: 0 0 auto;"></select>
	  <button type="button" id="applyChannel" class="btn btn-primary me-2">Apply</button>
	  <button type="button" id="troubleshootChannel" class="btn btn-secondary me-2">Force & Restart (8812au)</button>
	  <button type="button" id="restoreChannel" class="btn btn-secondary me-2">Restore & Restart</button>
	  <span id="channelStatus" class="text-success small"></span>
	</div>
  </div><!-- /chan -->

  <div data-feature="conf">
	<!-- VTX Power Output -->
	<div class="row mb-4">
	  <div class="col-md-6">
	    <label for="txPowerSlider">VTX Power Output</label>
	    <div class="form-text mb-1" style="font-size:0.85em;">
	      ← Pit mode | Extra →
	    </div>
	    <div class="d-flex align-items-center">
	      <input type="range" id="txPowerSlider" class="form-range me-3" min="0.2" max="1.2" step="0.1">
	      <span id="txPowerValue">--</span>
	    </div>
	  </div>
	</div>


	<!-- Video Mode -->
	<div class="mb-4 d-flex align-items-center">
	  <label for="videoMode" class="me-2">Video Mode</label>
	  <select id="videoMode" class="form-select me-2" style="width:auto;"></select>
	  <button id="applyVideo" class="btn btn-primary me-2">Apply</button>
	  <span id="videoStatus" class="text-success small"></span>
	</div>
	
  <!-- OSD Scale + MCS Source (half-width each) -->
  <div class="row">
    <!-- OSD Scale -->
    <div class="col-md-6 mb-4">
      <label for="osdSlider">OSD Size</label>

      <div class="d-flex align-items-center">
        <input type="range" id="osdSlider" class="form-range me-3" min="0.2" max="2.0" step="0.1">
        <span id="osdValue">--</span>
      </div>
    </div>
	
	<div class="row mb-4">
	  <!-- Flip / Overshoot Fix / Focus Mode -->
	  <div class="col-md-6">
		<div class="d-flex align-items-center mb-2">
		  <label class="me-2">Flip Image</label>
		  <div class="form-check form-switch">
			<input class="form-check-input" type="checkbox" id="flipToggle">
			<label class="form-check-label" for="flipToggle">Enable</label>
		  </div>
		  <span id="flipStatus" class="text-success small ms-2"></span>
		</div>

		<div class="d-flex align-items-center mb-1 mt-4">
		  <label class="me-2">Overshoot Fix</label>
		  <div class="form-check form-switch">
			<input class="form-check-input" type="checkbox" id="overshootFixToggle">
			<label class="form-check-label" for="overshootFixToggle">Enable</label>
		  </div>
		  <span id="overshootFixStatus" class="text-success small ms-2"></span>
		</div>
		<div class="form-text text-muted mb-2 ms-4" style="font-size:0.85em;">
		  Tip: enable reversal on VRX to fix washed out effect
		</div>
		<div id="hqIframesWrap" class="d-flex align-items-center mb-1 ms-4 mt-2 opacity-50 text-muted">
		  <label class="me-2" for="hqIframesLevel">HQ i-frames</label>
		  <select id="hqIframesLevel" class="form-select form-select-sm me-2" style="width:auto;" disabled>
			<option value="off">LQ (-12)</option>
			<option value="mq">MQ (-9)</option>
			<option value="mqplus">MQ+ (-6)</option>
			<option value="hq">HQ (Majestic default)</option>
		  </select>
		  <span id="hqIframesStatus" class="text-success small ms-2"></span>
		</div>

		<div id="focusModeWrap" class="d-flex align-items-center opacity-50 text-muted ms-4">
		  <label class="me-2">Focus Mode (HQ center)</label>
		  <div class="form-check form-switch">
			<input class="form-check-input" type="checkbox" id="focusModeToggle" disabled>
			<label class="form-check-label" for="focusModeToggle">Enable</label>
		  </div>
		  <span id="focusModeStatus" class="text-success small ms-2"></span>
		</div>
	  </div>

	  <!-- Flight Controller Serial Port -->
	  <div class="col-md-6">
		<label class="mb-1 d-block text-center">Flight Controller</label>
		<div class="d-flex justify-content-center">
		  <div class="form-check form-check-inline">
			<input class="form-check-input" type="radio" name="serialPort" id="serialNone" value="standalone">
			<label class="form-check-label" for="serialNone">None</label>
		  </div>
		  <div class="form-check form-check-inline">
			<input class="form-check-input" type="radio" name="serialPort" id="serial0" value="/dev/ttyS0">
			<label class="form-check-label" for="serial0">ttyS0</label>
		  </div>
		  <div class="form-check form-check-inline">
			<input class="form-check-input" type="radio" name="serialPort" id="serial1" value="/dev/ttyS1">
			<label class="form-check-label" for="serial1">ttyS1</label>
		  </div>
		  <div class="form-check form-check-inline">
			<input class="form-check-input" type="radio" name="serialPort" id="serial2" value="/dev/ttyS2">
			<label class="form-check-label" for="serial2">ttyS2</label>
		  </div>
		  <div class="form-check form-check-inline">
			<input class="form-check-input" type="radio" name="serialPort" id="serial3" value="/dev/ttyS3">
			<label class="form-check-label" for="serial3">ttyS3</label>
		  </div>
		</div>
		<div id="serialStatus" class="text-success small mt-1 text-center"></div>
	  </div>
	</div>


	<!-- MCS Cap sliders -->
	<div class="row">
	  <!-- Max MCS 20MHz -->
	  <div class="col-md-4 mb-4">
		<label for="maxMcs20">Max MCS 20MHz</label>
		<div class="d-flex align-items-center">
		  <input type="range" id="maxMcs20" class="form-range me-3" min="0" max="7" step="1">
		  <span id="maxMcs20Value">--</span>
		</div>
	  </div>

	  <!-- Max MCS 40MHz -->
	  <div class="col-md-4 mb-4">
		<label for="maxMcs40">Max MCS 40MHz</label>
		<div class="d-flex align-items-center">
		  <input type="range" id="maxMcs40" class="form-range me-3" min="0" max="7" step="1">
		  <span id="maxMcs40Value">--</span>
		</div>
	  </div>

	  <!-- Max MCS 80MHz -->
	  <div class="col-md-4 mb-4">
		<label for="maxMcs80">Max MCS 80MHz</label>
		<div class="d-flex align-items-center">
		  <input type="range" id="maxMcs80" class="form-range me-3" min="0" max="7" step="1">
		  <span id="maxMcs80Value">--</span>
		</div>
	  </div>
	</div>

	<!-- Retry Limits -->
	<div class="mb-4">
	  <h5 class="mb-2">Retry Limits</h5>
	  <div class="form-text mb-2 text-muted" style="font-size:0.85em;">
		How many times the radio retries a frame at its current rate before falling back to a
		lower, more robust MCS. Higher = more tolerant of brief transient loss without a
		visible quality drop; too high adds latency when a rate genuinely isn't working.
	  </div>
	  <div class="row">
		<div class="col-md-6 mb-2">
		  <label for="retryShortSlider">Retry Short Limit</label>
		  <div class="d-flex align-items-center">
			<input type="range" id="retryShortSlider" class="form-range me-3" min="1" max="15" step="1">
			<span id="retryShortValue">--</span>
		  </div>
		</div>
		<div class="col-md-6 mb-2">
		  <label for="retryLongSlider">Retry Long Limit</label>
		  <div class="d-flex align-items-center">
			<input type="range" id="retryLongSlider" class="form-range me-3" min="1" max="64" step="1">
			<span id="retryLongValue">--</span>
		  </div>
		</div>
	  </div>
	</div>

	<!-- MCS Shift + Throughput -->
	<div class="row">
	  <div class="col-md-6 mb-4">
		<label for="mcsShiftSlider">Link resilience</label>
		<div class="form-text mb-1" style="font-size:0.85em;">
		  ← Stupidly aggressive (higher MCS) | Stupidly conservative (lower MCS) →
		</div>
		<div class="d-flex align-items-center">
		  <input type="range" id="mcsShiftSlider" class="form-range me-3" min="-50" max="50" step="1">
		  <span id="mcsShiftValue">0</span>
		</div>
	  </div>
	  <div class="col-md-6 mb-4">
		<label for="throughputSlider">Maximum Throughput (%)</label>
		<div class="d-flex align-items-center">
		  <input type="range" id="throughputSlider" class="form-range me-3" min="10" max="100" step="1">
		  <span id="throughputValue">--%</span>
		</div>
	  </div>
	</div>


    <!-- MCS Source -->
    <div class="col-md-6 mb-4">
      <label class="mb-1 d-block text-center">LQ Consideration</label>
      <div class="d-flex justify-content-center">
        <div class="form-check form-check-inline">
          <input class="form-check-input" type="radio" name="mcsSource" id="mcsSourceLowest" value="lowest">
          <label class="form-check-label" for="mcsSourceLowest">Lowest</label>
        </div>
		<div class="form-check form-check-inline">
          <input class="form-check-input" type="radio" name="mcsSource" id="mcsSourceDownlink" value="downlink">
          <label class="form-check-label" for="mcsSourceDownlink">Downlink only</label>
        </div>
        <div class="form-check form-check-inline">
          <input class="form-check-input" type="radio" name="mcsSource" id="mcsSourceUplink" value="uplink">
          <label class="form-check-label" for="mcsSourceUplink">Uplink only</label>
        </div>
        <div class="form-check form-check-inline">
          <input class="form-check-input" type="radio" name="mcsSource" id="mcsSourceHighest" value="highest">
          <label class="form-check-label" for="mcsSourceHighest">Highest</label>
        </div>
        <div class="form-check form-check-inline">
          <input class="form-check-input" type="radio" name="mcsSource" id="mcsSourceBoth" value="both">
          <label class="form-check-label" for="mcsSourceBoth">Both</label>
        </div>

      </div>
      <div id="mcsSourceStatus" class="text-success small mt-1 text-center"></div>
    </div>
  </div>

  <!-- Temperature + Serial (half-width each) -->
  <div class="row">
    <!-- Temperature Throttling (°C) -->
    <div class="col-md-6 mb-4">
      <label for="tempSlider">Temp Throttle Threshold (°C)</label>

      <div class="d-flex align-items-center">
        <input type="range" id="tempSlider" class="form-range me-3" min="70" max="100" step="1">
        <span id="tempValue">--°C</span>
      </div>
    </div>
  </div>
  
	<!-- CPU Overclock -->
	<div class="col-md-6 mb-4">
	  <label for="cpuOcSlider">CPU Overclock</label>
	  <div class="d-flex align-items-center">
		<input type="range" id="cpuOcSlider" class="form-range me-3 flex-grow-1" min="0" max="8" step="1">
		<span id="cpuOcValue" class="text-nowrap">--</span>
	  </div>
	</div>
  </div><!-- /conf -->


  <!-- System -->
  <div class="row mb-4">
    <div class="col-12">
      <label class="d-block mb-2">System</label>
      <button type="button" id="rebootVtx" class="btn btn-danger btn-sm">Reboot VTX</button>
      <span id="rebootStatus" class="small ms-2"></span>
    </div>
  </div>

</div>

<script>

// ---- WLAN SSID + Passphrase ----
async function loadWifi() {
  try {
    const resp = await fetch('/cgi-bin/aalinkFPV-wlan.cgi?action=get');
    const data = await resp.json();
    document.getElementById('wlanSsid').value = data.wlanssid || '';
    document.getElementById('wlanPass').value = data.wlanpass || '';
  } catch (e) {
    console.error('Failed to load Wi-Fi settings:', e);
  }
}

async function applyWifi() {
  const ssid = document.getElementById('wlanSsid').value.trim();
  const pass = document.getElementById('wlanPass').value.trim();
  const statusEl = document.getElementById('wifiStatus');

  if (!ssid) {
    statusEl.textContent = "SSID cannot be empty.";
    statusEl.className = "text-danger small ms-2 mb-2";
    return;
  }
  if (pass.length < 8) {
    statusEl.textContent = "Password must be at least 8 characters.";
    statusEl.className = "text-danger small ms-2 mb-2";
    return;
  }

  statusEl.textContent = "Applying & restarting...";
  statusEl.className = "text-primary small ms-2 mb-2";

  await fetch(`/cgi-bin/aalinkFPV-wlan.cgi?action=set&ssid=${encodeURIComponent(ssid)}&pass=${encodeURIComponent(pass)}`);

  setTimeout(() => {
    statusEl.textContent = "✔ Changes applied. Rebooting...";
    statusEl.className = "text-success small ms-2 mb-2";
  }, 1000);
}

document.getElementById('applyWifi').onclick = applyWifi;



async function loadVideoModes() {
  const resp = await fetch('/cgi-bin/aalinkFPV-video.cgi?action=list');
  const data = await resp.json();
  const select = document.getElementById('videoMode');
  select.innerHTML = '';
  data.modes.forEach(m => {
    let opt = document.createElement('option');
    opt.value = m;
    opt.textContent = m;
    if (m === data.current) opt.selected = true;
    select.appendChild(opt);
  });
  adjustSelectWidth(select);
}

async function applyVideo() {
  const statusEl = document.getElementById("videoStatus");
  statusEl.textContent = "Applying...";
  statusEl.classList.remove("text-danger");
  statusEl.classList.add("text-primary");

  const mode = document.getElementById('videoMode').value;
  await fetch('/cgi-bin/aalinkFPV-video.cgi?action=set&mode=' + encodeURIComponent(mode));

  setTimeout(() => {
    statusEl.textContent = "✔ Applied";
    statusEl.classList.remove("text-primary");
    statusEl.classList.add("text-success");
  }, 5000);
}

// ---- Flip Image ----
async function loadFlip() {
  const resp = await fetch('/cgi-bin/aalinkFPV-cli-maj.cgi?action=get');
  const data = await resp.json();
  const toggle = document.getElementById('flipToggle');
  toggle.checked = data.flipped;
}

async function applyFlip(enabled) {
  const statusEl = document.getElementById("flipStatus");
  statusEl.textContent = "Applying...";
  statusEl.classList.remove("text-danger");
  statusEl.classList.add("text-primary");

  await fetch('/cgi-bin/aalinkFPV-cli-maj.cgi?action=set&value=' + (enabled ? "true" : "false"));

  setTimeout(() => {
    statusEl.textContent = "✔ Applied";
    statusEl.classList.remove("text-primary");
    statusEl.classList.add("text-success");
  }, 2000);
}

document.getElementById('flipToggle').onchange = (e) => applyFlip(e.target.checked);

function setToggleAvailability(wrapId, toggleId, parentEnabled) {
  const wrap = document.getElementById(wrapId);
  const toggle = document.getElementById(toggleId);

  toggle.disabled = !parentEnabled;
  if (!parentEnabled) {
    wrap.classList.add('opacity-50', 'text-muted');
  } else {
    wrap.classList.remove('opacity-50', 'text-muted');
  }
}

function setFocusModeAvailability(parentEnabled) {
  setToggleAvailability('focusModeWrap', 'focusModeToggle', parentEnabled);
}

function setHqIframesAvailability(parentEnabled) {
  setToggleAvailability('hqIframesWrap', 'hqIframesLevel', parentEnabled);
}

// ---- Bitrate Overshoot Fix (sensorConfig _colortrans) ----
async function loadOvershootFix() {
  const resp = await fetch('/cgi-bin/aalinkFPV-cli-maj.cgi?action=get_overshoot_fix');
  const data = await resp.json();

  const toggle = document.getElementById('overshootFixToggle');
  const enabled = !!data.enabled;
  toggle.checked = enabled;

  setFocusModeAvailability(enabled);
  setHqIframesAvailability(enabled);

  // Only load gated options when Overshoot Fix is enabled
  if (enabled) {
    loadFocusMode();
    loadHqIframes();
  } else {
    document.getElementById('focusModeToggle').checked = false;
    document.getElementById('hqIframesLevel').value = 'off';
  }
}

async function applyOvershootFix(enabled) {
  const statusEl = document.getElementById('overshootFixStatus');
  statusEl.textContent = "Applying...";
  statusEl.classList.remove("text-danger");
  statusEl.classList.add("text-primary");

  const resp = await fetch('/cgi-bin/aalinkFPV-cli-maj.cgi?action=set_overshoot_fix&value=' + (enabled ? 'true' : 'false'));
  const data = await resp.json();

  const nowEnabled = !!data.enabled;
  document.getElementById('overshootFixToggle').checked = nowEnabled;

  // Gate dependent options
  setFocusModeAvailability(nowEnabled);
  setHqIframesAvailability(nowEnabled);

  if (nowEnabled) {
    loadFocusMode();
    loadHqIframes();
  } else {
    // Keep dependencies sane: if Overshoot Fix is turned off, force children off.
    document.getElementById('focusModeToggle').checked = false;
    await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=focusmode&action=set&value=false');
    document.getElementById('hqIframesLevel').value = 'off';
    await fetch('/cgi-bin/aalinkFPV-cli-maj.cgi?action=set_hq_iframes&value=false');
  }

  setTimeout(() => {
    statusEl.textContent = "✔ Applied";
    statusEl.classList.remove("text-primary");
    statusEl.classList.add("text-success");
  }, 1500);
}

document.getElementById('overshootFixToggle').onchange = (e) => applyOvershootFix(e.target.checked);

// ---- Focus Mode (SIMPLE_ROIQP) ----
async function loadFocusMode() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=focusmode&action=get');
  const data = await resp.json();
  const toggle = document.getElementById('focusModeToggle');
  toggle.checked = !!data.enabled;
}

async function applyFocusMode(enabled) {
  const statusEl = document.getElementById('focusModeStatus');
  statusEl.textContent = "Applying...";
  statusEl.classList.remove("text-danger");
  statusEl.classList.add("text-primary");

  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=focusmode&action=set&value=' + (enabled ? 'true' : 'false'));

  setTimeout(() => {
    statusEl.textContent = "✔ Applied";
    statusEl.classList.remove("text-primary");
    statusEl.classList.add("text-success");
  }, 1500);
}

document.getElementById('focusModeToggle').onchange = (e) => applyFocusMode(e.target.checked);

// ---- HQ I-frames (.video0.qpDelta) ----
async function loadHqIframes() {
  const resp = await fetch('/cgi-bin/aalinkFPV-cli-maj.cgi?action=get_hq_iframes');
  const data = await resp.json();
  const sel = document.getElementById('hqIframesLevel');
  sel.value = data.level || (data.enabled ? 'hq' : 'off');
}

async function applyHqIframes(level) {
  const statusEl = document.getElementById('hqIframesStatus');
  statusEl.textContent = "Applying...";
  statusEl.classList.remove("text-danger");
  statusEl.classList.add("text-primary");

  const resp = await fetch('/cgi-bin/aalinkFPV-cli-maj.cgi?action=set_hq_iframes&value=' + encodeURIComponent(level));
  const data = await resp.json();
  document.getElementById('hqIframesLevel').value = data.level || (data.enabled ? 'hq' : 'off');

  setTimeout(() => {
    statusEl.textContent = "✔ Applied";
    statusEl.classList.remove("text-primary");
    statusEl.classList.add("text-success");
  }, 1500);
}

document.getElementById('hqIframesLevel').onchange = (e) => applyHqIframes(e.target.value);

async function loadChannels() {
  const resp = await fetch('/cgi-bin/aalinkFPV-channel.cgi?action=list');
  const data = await resp.json();
  channelDataCache = data;

  // --- NEW: detect width of current channel before populating ---
  const cur = (data.current || "").toString();
  if (cur.includes('_')) {
    const [a, b] = cur.split('_').map(x => parseInt(x, 10));
    if (Number.isFinite(a) && Number.isFinite(b)) {
      currentBw = Math.abs(b - a) <= 8 ? 40 : 80;
    } else {
      currentBw = 20;
    }
  } else {
    currentBw = 20;
  }

  // Update the radio button for current width
  const selId = (currentBw === 20) ? 'bw20' : (currentBw === 40 ? 'bw40' : 'bw80');
  const bwRadio = document.getElementById(selId);
  if (bwRadio) bwRadio.checked = true;

  // Then populate the list normally
  populateChannels(currentBw);
}

function populateChannels(bw) {
  if (!channelDataCache || !channelDataCache.channels) return;
  const select = document.getElementById('apChannel');
  select.innerHTML = '';

  // classify each channel by pattern
  const ch20 = channelDataCache.channels.filter(ch => !ch.includes('_'));
  const ch40 = channelDataCache.channels.filter(ch => ch.includes('_') && ch.split('_')[1] - ch.split('_')[0] <= 8);
  const ch80 = channelDataCache.channels.filter(ch => ch.includes('_') && ch.split('_')[1] - ch.split('_')[0] > 8);

  let list = ch20;
  if (bw === 40) list = ch40;
  if (bw === 80) list = ch80;

  list.forEach(ch => {
    const opt = document.createElement('option');
    opt.value = ch;
    opt.textContent = ch;
    if (ch === channelDataCache.current) opt.selected = true;
    select.appendChild(opt);
  });

  requestAnimationFrame(() => adjustSelectWidth(select));
}


document.querySelectorAll("input[name='bwMode']").forEach(btn => {
  btn.addEventListener('change', e => {
    currentBw = parseInt(e.target.value);
    populateChannels(currentBw);
  });
});


async function applyChannel() {
  const statusEl = document.getElementById("channelStatus");
  statusEl.textContent = "Applying...";
  statusEl.classList.remove("text-danger");
  statusEl.classList.add("text-primary");

  const ch = document.getElementById('apChannel').value;
  await fetch('/cgi-bin/aalinkFPV-channel.cgi?action=set&channel=' + encodeURIComponent(ch));

  setTimeout(() => {
    statusEl.textContent = "✔ Applied";
    statusEl.classList.remove("text-primary");
    statusEl.classList.add("text-success");
  }, 3000);
}

function showStatus(el, msg) {
  const span = document.getElementById(el);
  span.textContent = msg;
  setTimeout(() => { span.textContent = ""; }, 2000);
}

// Adjust dropdown width to longest option (accounts for padding/border/caret)
function adjustSelectWidth(select) {
  const cs = getComputedStyle(select);

  // measure text with the same font
  const probe = document.createElement("span");
  probe.style.visibility = "hidden";
  probe.style.position = "fixed";
  probe.style.whiteSpace = "nowrap";
  probe.style.font = cs.font;
  document.body.appendChild(probe);

  let max = 0;
  for (const opt of select.options) {
    probe.textContent = opt.textContent;
    max = Math.max(max, probe.offsetWidth);
  }
  document.body.removeChild(probe);

  const pad = parseFloat(cs.paddingLeft) + parseFloat(cs.paddingRight);
  const border = parseFloat(cs.borderLeftWidth) + parseFloat(cs.borderRightWidth);

  // extra for the dropdown caret and breathing room
  const extra = 28;
  const px = Math.ceil(max + pad + border + extra);

  select.style.width = px + "px";
  select.style.flex = "0 0 auto";   // don't let flexbox shrink it
  if (!select.style.minWidth) select.style.minWidth = "12rem"; // safety floor
}

async function loadMcsShift() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=mcsshift&action=get');
  const data = await resp.json();
  const slider = document.getElementById('mcsShiftSlider');
  slider.value = data.mcsShift;
  document.getElementById('mcsShiftValue').textContent = data.mcsShift;
}

async function applyMcsShift(val) {
  document.getElementById('mcsShiftValue').textContent = val;
  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=mcsshift&action=set&value=' + val);
}

document.getElementById('mcsShiftSlider').onchange = (e) => {
  applyMcsShift(e.target.value);
};

// ---- OSD Scale (float 0.2 - 2.0) ----
async function loadOsdScale() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=osdscale&action=get');
  const data = await resp.json();
  const slider = document.getElementById('osdSlider');
  const valueEl = document.getElementById('osdValue');

  // Fallback if backend missing
  const v = (typeof data.osdScale === 'number') ? data.osdScale : 1.0;

  slider.value = v.toFixed(1);
  valueEl.textContent = v.toFixed(1);
}

async function applyOsdScale(val) {
  // Clamp + normalize to one decimal
  let v = Math.max(0.2, Math.min(2.0, parseFloat(val)));
  v = Math.round(v * 10) / 10;

  document.getElementById('osdValue').textContent = v.toFixed(1);
  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=osdscale&action=set&value=' + encodeURIComponent(v));
}

document.getElementById('osdSlider').onchange = (e) => applyOsdScale(e.target.value);

// ---- MCS Source ("lowest" | "downlink" | "uplink" | "highest" | "both") ----
async function loadMcsSource() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=mcssource&action=get');
  const data = await resp.json();
  const valid = ['lowest', 'downlink', 'uplink', 'highest', 'both'];
  const cur = valid.includes(data.mcsSource) ? data.mcsSource : 'lowest';

  document.getElementById('mcsSourceLowest').checked   = (cur === 'lowest');
  document.getElementById('mcsSourceDownlink').checked = (cur === 'downlink');
  document.getElementById('mcsSourceUplink').checked   = (cur === 'uplink');
  document.getElementById('mcsSourceHighest').checked  = (cur === 'highest');
  document.getElementById('mcsSourceBoth').checked     = (cur === 'both');
}

async function applyMcsSource(val) {
  const statusEl = document.getElementById('mcsSourceStatus');
  statusEl.textContent = "Applying...";
  statusEl.classList.remove("text-danger");
  statusEl.classList.add("text-primary");

  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=mcssource&action=set&value=' + encodeURIComponent(val));

  setTimeout(() => {
    statusEl.textContent = "✔ Applied";
    statusEl.classList.remove("text-primary");
    statusEl.classList.add("text-success");
  }, 1500);
}

document.querySelectorAll("input[name='mcsSource']").forEach(el => {
  el.addEventListener("change", () => applyMcsSource(el.value));
});

// ---- Throughput Slider ----
async function loadThroughput() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=throughput&action=get');
  const data = await resp.json();
  const slider = document.getElementById('throughputSlider');
  const value = document.getElementById('throughputValue');
  slider.value = data.throughput;
  value.textContent = data.throughput + "%";
}

async function applyThroughput(val) {
  document.getElementById('throughputValue').textContent = val + "%";
  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=throughput&action=set&value=' + val);
}

document.getElementById('throughputSlider').onchange = (e) => {
  applyThroughput(e.target.value);
};

// ---- Temperature ----
async function loadTemp() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=temp&action=get');
  const data = await resp.json();
  const slider = document.getElementById('tempSlider');
  const value = document.getElementById('tempValue');
  slider.value = data.highTemp;
  value.textContent = data.highTemp + "°C";
}
async function applyTemp(val) {
  document.getElementById('tempValue').textContent = val + "°C";
  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=temp&action=set&value=' + encodeURIComponent(val));
}
document.getElementById('tempSlider').onchange = (e) => applyTemp(e.target.value);

// Troubleshoot button
document.getElementById('troubleshootChannel').onclick = async () => {
  const ch = document.getElementById('apChannel').value;
  if (!confirm(
    "Warning! Setting unsupported channel may require Ethernet connection to reload this page and restore default.\n\nProceed?"
  )) return;

  const resp = await fetch('/cgi-bin/aalinkFPV-channel-troubleshoot.cgi?action=set&channel=' + encodeURIComponent(ch));
  if (resp.ok) {
    showStatus('channelStatus', '✔ Troubleshoot applied');
  } else {
    showStatus('channelStatus', '⚠ Failed');
  }
};

// Restore Default button
document.getElementById('restoreChannel').onclick = async () => {
  const resp = await fetch('/cgi-bin/aalinkFPV-channel-troubleshoot.cgi?action=restore');
  if (resp.ok) {
    showStatus('channelStatus', '✔ Restored to default');
    loadChannels(); // refresh UI to reflect channel 157
  } else {
    showStatus('channelStatus', '⚠ Failed');
  }
};


// ---- Serial ----
async function loadSerial() {
  const resp = await fetch('/cgi-bin/aalinkFPV-serial.cgi?action=get');
  const data = await resp.json();
  document.querySelectorAll("input[name='serialPort']").forEach(el => {
    el.checked = (el.value === data.current);
  });
}
async function applySerial(val) {
  const statusEl = document.getElementById('serialStatus');
  statusEl.textContent = "Applying...";
  statusEl.classList.remove("text-danger");
  statusEl.classList.add("text-primary");

  await fetch('/cgi-bin/aalinkFPV-serial.cgi?action=set&value=' + encodeURIComponent(val));

  setTimeout(() => {
    statusEl.textContent = "✔ Applied";
    statusEl.classList.remove("text-primary");
    statusEl.classList.add("text-success");
  }, 2000);
}
document.querySelectorAll("input[name='serialPort']").forEach(el => {
  el.addEventListener("change", () => applySerial(el.value));
});

document.getElementById('applyVideo').onclick = applyVideo;
document.getElementById('applyChannel').onclick = applyChannel;

document.getElementById('rebootVtx').onclick = async () => {
  if (!confirm("Reboot the VTX now? (You will lose connection for ~30-60 seconds)")) return;

  const st = document.getElementById('rebootStatus');
  st.textContent = "Rebooting...";
  st.className = "small ms-2 text-danger";

  // Fire-and-forget; the request may fail once the reboot begins.
  try { await fetch('/cgi-bin/aalinkFPV.cgi?action=reboot', { cache: 'no-store' }); } catch (e) {}
};



function updateTxPowerDisplay(v) {
  const valueEl = document.getElementById('txPowerValue');
  valueEl.textContent = v.toFixed(1);

  // Reset classes
  valueEl.classList.remove("text-success", "text-danger", "text-dark");

  if (v <= 0.3) {
    valueEl.classList.add("text-success"); // Pit mode
  } else if (v > 1.0) {
    valueEl.classList.add("text-danger"); // In the red
  } else {
    valueEl.classList.add("text-dark"); // Normal
  }
}

// ----- MCS Cap
async function loadMaxMcs(module, sliderId, valueId) {
  const resp = await fetch(`/cgi-bin/aalinkFPV-conf.cgi?module=${module}&action=get`);
  const data = await resp.json();
  const maxVal = Math.max(data.EU || 0, data.AU || 0, data.BU || 0);
  document.getElementById(sliderId).value = maxVal;
  document.getElementById(valueId).textContent = maxVal;
}

async function applyMaxMcs(module, val, valueId) {
  document.getElementById(valueId).textContent = val;
  await fetch(`/cgi-bin/aalinkFPV-conf.cgi?module=${module}&action=set&value=${val}`);
}

document.getElementById('maxMcs20').onchange = (e) => applyMaxMcs('max_mcs_20', e.target.value, 'maxMcs20Value');
document.getElementById('maxMcs40').onchange = (e) => applyMaxMcs('max_mcs_40', e.target.value, 'maxMcs40Value');
document.getElementById('maxMcs80').onchange = (e) => applyMaxMcs('max_mcs_80', e.target.value, 'maxMcs80Value');

// ---- Retry Limits (short/long) ----
async function loadRetryShort() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=retry_short&action=get');
  const data = await resp.json();
  const v = (typeof data.retryShort === 'number') ? data.retryShort : 7;
  document.getElementById('retryShortSlider').value = v;
  document.getElementById('retryShortValue').textContent = v;
}
async function applyRetryShort(val) {
  document.getElementById('retryShortValue').textContent = val;
  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=retry_short&action=set&value=' + encodeURIComponent(val));
}
document.getElementById('retryShortSlider').onchange = (e) => applyRetryShort(e.target.value);

async function loadRetryLong() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=retry_long&action=get');
  const data = await resp.json();
  const v = (typeof data.retryLong === 'number') ? data.retryLong : 4;
  document.getElementById('retryLongSlider').value = v;
  document.getElementById('retryLongValue').textContent = v;
}
async function applyRetryLong(val) {
  document.getElementById('retryLongValue').textContent = val;
  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=retry_long&action=set&value=' + encodeURIComponent(val));
}
document.getElementById('retryLongSlider').onchange = (e) => applyRetryLong(e.target.value);


// ---- Throughput Slider ----
async function loadThroughput() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=throughput&action=get');
  const data = await resp.json();
  const slider = document.getElementById('throughputSlider');
  const value = document.getElementById('throughputValue');
  slider.value = data.throughput;
  value.textContent = data.throughput + "%";
}


// ---- VTX Power Output (float 0.2 - 1.2) ----
async function loadTxPower() {
  const resp = await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=txPower&action=get');
  const data = await resp.json();
  const slider = document.getElementById('txPowerSlider');
  const valueEl = document.getElementById('txPowerValue');

  const v = (typeof data.txPower === 'number') ? data.txPower : 1.0;
  slider.value = v.toFixed(1);
  valueEl.textContent = v.toFixed(1);
}

async function applyTxPower(val) {
  let v = Math.max(0.2, Math.min(1.2, parseFloat(val)));
  v = Math.round(v * 10) / 10;

  document.getElementById('txPowerValue').textContent = v.toFixed(1);
  await fetch('/cgi-bin/aalinkFPV-conf.cgi?module=txPower&action=set&value=' + encodeURIComponent(v));
}

document.getElementById('txPowerSlider').onchange = (e) => applyTxPower(e.target.value);

// ---- CPU Overclock ----
const ocSteps = ["none", "850", "900", "950", "1000", "1050", "1100", "1150", "1200"];

async function loadCpuOc() {
  const resp = await fetch('/cgi-bin/aalinkFPV-cpu-oc.cgi?action=get');
  const data = await resp.json();
  const slider = document.getElementById('cpuOcSlider');
  const valueEl = document.getElementById('cpuOcValue');

  let idx = ocSteps.indexOf(data.current);
  if (idx === -1) idx = 0;
  slider.value = idx;

  const val = ocSteps[idx];
  valueEl.textContent = (val === "none") ? "none" : val + " MHz";
}

async function applyCpuOc(val) {
  const idx = parseInt(val);
  const sel = ocSteps[idx];
  const valueEl = document.getElementById('cpuOcValue');

  valueEl.textContent = (sel === "none") ? "none" : sel + " MHz";
  await fetch('/cgi-bin/aalinkFPV-cpu-oc.cgi?action=set&value=' + encodeURIComponent(sel));
}

document.getElementById('cpuOcSlider').onchange = (e) => applyCpuOc(e.target.value);

loadWifi();
loadVideoModes();
loadChannels();
loadThroughput();
loadTemp();
loadSerial();
loadFlip();
loadOvershootFix();
loadMcsShift();
loadOsdScale();
loadMcsSource();
loadTxPower();
loadMaxMcs('max_mcs_20', 'maxMcs20', 'maxMcs20Value');
loadMaxMcs('max_mcs_40', 'maxMcs40', 'maxMcs40Value');
loadMaxMcs('max_mcs_80', 'maxMcs80', 'maxMcs80Value');
loadRetryShort();
loadRetryLong();
loadCpuOc();

// ---- Feature detection: show a section group only if its backend cgi is installed. ----
// Lets the two apply scripts compose. The wlan/channel script installs aalinkFPV-channel.cgi
// (reveals the data-feature="chan" group); the webui-extras script installs aalinkFPV-conf.cgi
// (reveals the data-feature="conf" group). Install either -> only its group shows; install both
// -> full dashboard. Order-independent: both scripts ship this identical page, and what's visible
// depends only on which backend cgi files are present. Sections stay in the DOM (hidden, not
// removed) so all the JS wiring above keeps working.
(async function () {
  async function haveCgi(name) {
    try { const r = await fetch('/cgi-bin/' + name + '?action=ping', { cache: 'no-store' }); return r.status !== 404; }
    catch (e) { return false; }
  }
  const results = await Promise.all([
    haveCgi('aalinkFPV-channel.cgi'),
    haveCgi('aalinkFPV-conf.cgi')
  ]);
  if (!results[0]) document.querySelectorAll('[data-feature="chan"]').forEach(function (el) { el.style.display = 'none'; });
  if (!results[1]) document.querySelectorAll('[data-feature="conf"]').forEach(function (el) { el.style.display = 'none'; });
})();

</script>

<%in p/footer.cgi %>
