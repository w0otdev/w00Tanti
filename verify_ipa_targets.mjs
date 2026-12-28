// Self-check: verifies every class, ivar, instance/class selector, Objective-C method ABI encoding,
// and notification string referenced by Tweak.m against BOTH real IPAs:
//   1) Messenger 591 (LightSpeedCore + LightSpeedEngine)
//   2) Facebook 588.1.0 (Facebook + FBSharedFramework + FBCameraFramework)
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
import os from 'node:os';
import path from 'node:path';

const LAYOUT_ONLY = process.argv.includes('--layout-only');
const ANTI_ONLY = process.argv.includes('--anti-only');
const posArgs = process.argv.slice(2).filter(a => !a.startsWith('--'));
const MESSENGER_IPA = posArgs[0] || (
  fs.existsSync('c:\\Users\\w00t\\Downloads\\AyuGram Desktop\\Messenger-591-LEM-2.1.3.ipa')
    ? 'c:\\Users\\w00t\\Downloads\\AyuGram Desktop\\Messenger-591-LEM-2.1.3.ipa'
    : 'c:\\Users\\w00t\\Downloads\\Messenger_lemmod_.ipa'
);
const FACEBOOK_IPA = posArgs[1] || 'c:\\Users\\w00t\\Downloads\\Facebook_588.1.0_MaxFB_v1.0.85.ipa';
const FACEBOOK_PV_IPA = posArgs[2] || 'c:\\Users\\w00t\\Downloads\\AyuGram Desktop\\Facebook-PV.ipa';
const BASE_DIR = path.resolve(path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1')));
const TWEAK_PATH = path.join(BASE_DIR, 'Tweak.m');
const ANTI_PATH = path.join(BASE_DIR, 'w00tanti.m');
const LAYOUT_PATH = path.join(BASE_DIR, 'W00TLayout.m');
const MAKEFILE_PATH = path.join(BASE_DIR, 'Makefile');

function readCStr(buf, off, maxLen = 1024) {
  if (off < 0 || off >= buf.length) return '';
  let end = off;
  const lim = Math.min(buf.length, off + maxLen);
  while (end < lim && buf[end] !== 0) end++;
  return buf.subarray(off, end).toString('utf8');
}

function extractEntries(ipaPath, entries) {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'srl-verify-'));
  const outPaths = {};
  const psPairs = entries.map(([zipEntry, name]) => {
    const dest = path.join(tmpDir, name);
    outPaths[name] = dest;
    return `@('${zipEntry.replace(/'/g, "''")}', '${dest.replace(/'/g, "''")}')`;
  }).join(',\n      ');
  const ps = `
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $z = [System.IO.Compression.ZipFile]::OpenRead('${ipaPath.replace(/'/g, "''")}')
    foreach ($pair in @(
      ${psPairs}
    )) {
      $e = $z.GetEntry($pair[0])
      if (-not $e) { throw "Missing $($pair[0]) in IPA" }
      [System.IO.Compression.ZipFileExtensions]::ExtractToFile($e, $pair[1], $true)
    }
    $z.Dispose()
  `;
  execFileSync('pwsh', ['-NoProfile', '-Command', ps], { stdio: 'inherit' });
  return { tmpDir, outPaths };
}

function parseObjCIndex(binPath) {
  const buf = fs.readFileSync(binPath);
  assert.equal(buf.readUInt32LE(0), 0xfeedfacf, `Expected 64-bit Mach-O: ${binPath}`);
  const ncmds = buf.readUInt32LE(16);
  const segments = [], sections = [];
  let off = 32;
  for (let i = 0; i < ncmds; i++) {
    const cmd = buf.readUInt32LE(off);
    const cmdsize = buf.readUInt32LE(off + 4);
    if (cmd === 0x19) {
      const segname = readCStr(buf, off + 8, 16);
      const vmaddr = buf.readBigUInt64LE(off + 24);
      const fileoff = buf.readBigUInt64LE(off + 40);
      const filesize = buf.readBigUInt64LE(off + 48);
      const nsects = buf.readUInt32LE(off + 64);
      segments.push({ segname, vmaddr, fileoff, filesize });
      let so = off + 72;
      for (let s = 0; s < nsects; s++) {
        sections.push({
          sectname: readCStr(buf, so, 16),
          addr: buf.readBigUInt64LE(so + 32),
          size: buf.readBigUInt64LE(so + 40),
          offset: buf.readUInt32LE(so + 48),
        });
        so += 80;
      }
    }
    off += cmdsize;
  }
  const baseVm = segments.find(s => s.segname === '__TEXT').vmaddr;
  const vmToOff = (vm) => {
    for (const seg of segments) {
      if (seg.filesize > 0n && vm >= seg.vmaddr && vm < seg.vmaddr + seg.filesize) {
        return Number(seg.fileoff + (vm - seg.vmaddr));
      }
    }
    return -1;
  };
  const decodePtr = (raw) => {
    if (!raw) return 0n;
    if (vmToOff(raw) >= 0) return raw;
    if ((raw >> 63n) & 1n) return 0n;
    if ((raw >> 62n) & 1n) {
      const t = baseVm + (raw & 0xffffffffn);
      if (vmToOff(t) >= 0) return t;
    }
    for (const cand of [baseVm + (raw & 0xfffffffffn), raw & 0xfffffffffn, raw & 0x7ffffffffffn]) {
      if (vmToOff(cand) >= 0) return cand;
    }
    return 0n;
  };
  const getSec = (n) => sections.find(s => s.sectname === n);

  const parseMethods = (mlVm) => {
    const map = new Map();
    const o = vmToOff(mlVm);
    if (o < 0 || o + 8 > buf.length) return map;
    const ef = buf.readUInt32LE(o), cnt = buf.readUInt32LE(o + 4);
    const isSmall = (ef & 0x80000000) !== 0, isDirect = (ef & 0x40000000) !== 0, es = ef & 0xffff;
    if (cnt > 20000 || (isSmall && es !== 12) || (!isSmall && es !== 24)) return map;
    let co = o + 8, cv = mlVm + 8n;
    for (let i = 0; i < cnt; i++) {
      if (co + es > buf.length) break;
      let name = '', types = '';
      if (isSmall) {
        const np = cv + BigInt(buf.readInt32LE(co));
        if (isDirect) name = readCStr(buf, vmToOff(np));
        else {
          const sro = vmToOff(np);
          const dec = sro >= 0 ? decodePtr(buf.readBigUInt64LE(sro)) : 0n;
          name = readCStr(buf, dec ? vmToOff(dec) : sro);
        }
        types = readCStr(buf, vmToOff(cv + 4n + BigInt(buf.readInt32LE(co + 4))), 256);
      } else {
        name = readCStr(buf, vmToOff(decodePtr(buf.readBigUInt64LE(co))));
        types = readCStr(buf, vmToOff(decodePtr(buf.readBigUInt64LE(co + 8))), 256);
      }
      map.set(name, types);
      co += es; cv += BigInt(es);
    }
    return map;
  };

  const classes = new Map();
  const csec = getSec('__objc_classlist');
  if (csec) {
    for (let i = 0; i < Number(csec.size) / 8; i++) {
      const clsVm = decodePtr(buf.readBigUInt64LE(csec.offset + i * 8));
      const co = vmToOff(clsVm); if (co < 0) continue;
      const roOff = vmToOff(decodePtr(buf.readBigUInt64LE(co + 32) & ~7n)); if (roOff < 0) continue;
      const name = readCStr(buf, vmToOff(decodePtr(buf.readBigUInt64LE(roOff + 24))), 256);
      const ivars = new Map();
      const ivVm = decodePtr(buf.readBigUInt64LE(roOff + 48));
      if (ivVm) {
        const io = vmToOff(ivVm);
        if (io >= 0 && io + 8 <= buf.length) {
          const es = buf.readUInt32LE(io), ic = buf.readUInt32LE(io + 4);
          if (ic < 5000 && es >= 24) {
            for (let j = 0; j < ic; j++) {
              const cur = io + 8 + j * es;
              if (cur + es > buf.length) break;
              const n = readCStr(buf, vmToOff(decodePtr(buf.readBigUInt64LE(cur + 8))), 256);
              const t = readCStr(buf, vmToOff(decodePtr(buf.readBigUInt64LE(cur + 16))), 256);
              ivars.set(n, t);
            }
          }
        }
      }
      const methods = parseMethods(decodePtr(buf.readBigUInt64LE(roOff + 32)));
      let classMethods = new Map();
      const metaVm = decodePtr(buf.readBigUInt64LE(co));
      const mo = vmToOff(metaVm);
      if (mo >= 0) {
        const mroOff = vmToOff(decodePtr(buf.readBigUInt64LE(mo + 32) & ~7n));
        if (mroOff >= 0) {
          classMethods = parseMethods(decodePtr(buf.readBigUInt64LE(mroOff + 32)));
        }
      }
      classes.set(name, { ivars, methods, classMethods });
    }
  }

  const catsec = getSec('__objc_catlist');
  if (catsec) {
    for (let i = 0; i < Number(catsec.size) / 8; i++) {
      const catVm = decodePtr(buf.readBigUInt64LE(catsec.offset + i * 8));
      const co = vmToOff(catVm); if (co < 0) continue;
      const clsVm = decodePtr(buf.readBigUInt64LE(co + 8));
      if (!clsVm) continue;
      const clo = vmToOff(clsVm); if (clo < 0) continue;
      const ro = vmToOff(decodePtr(buf.readBigUInt64LE(clo + 32) & ~7n)); if (ro < 0) continue;
      const cname = readCStr(buf, vmToOff(decodePtr(buf.readBigUInt64LE(ro + 24))), 256);
      const entry = classes.get(cname);
      if (!entry) continue;
      for (const [k, v] of parseMethods(decodePtr(buf.readBigUInt64LE(co + 16)))) entry.methods.set(k, v);
      for (const [k, v] of parseMethods(decodePtr(buf.readBigUInt64LE(co + 24)))) entry.classMethods.set(k, v);
    }
  }
  const exports = new Map();
  let eoff = 32;
  for (let i = 0; i < ncmds; i++) {
    const cmd = buf.readUInt32LE(eoff), cs = buf.readUInt32LE(eoff + 4);
    if (cmd === 0x80000033) {
      const start = buf.readUInt32LE(eoff + 8), end = start + buf.readUInt32LE(eoff + 12);
      const readULEB = (p) => {
        let v = 0n, s = 0n;
        while (p < end) { const b = buf[p++]; v |= BigInt(b & 0x7f) << s; if ((b & 0x80) === 0) break; s += 7n; }
        return [v, p];
      };
      const walk = (nodeOff, prefix) => {
        let p = start + nodeOff;
        if (p >= end) return;
        const [ts, p1] = readULEB(p);
        p = p1;
        if (ts > 0n) {
          const [fl, p2] = readULEB(p);
          if ((fl & 3n) === 0n) { const [ov] = readULEB(p2); exports.set(prefix, baseVm + ov); }
          p = p1 + Number(ts);
        }
        if (p >= end) return;
        const cc = buf[p++];
        for (let c = 0; c < cc; c++) {
          let edge = '';
          while (p < end && buf[p] !== 0) edge += String.fromCharCode(buf[p++]);
          p++;
          const [co, pn] = readULEB(p);
          p = pn;
          walk(Number(co), prefix + edge);
        }
      };
      walk(0, '');
    }
    eoff += cs;
  }
  return { buf, vmToOff, classes, exports, latin1: buf.toString('latin1') };
}

const tweakSrc = fs.readFileSync(TWEAK_PATH, 'utf8');
const antiSrc = fs.readFileSync(ANTI_PATH, 'utf8');
const layoutSrc = fs.readFileSync(LAYOUT_PATH, 'utf8');
const makefileSrc = fs.readFileSync(MAKEFILE_PATH, 'utf8');
assert.ok(makefileSrc.includes('-framework Security'), 'Makefile must link -framework Security for w00tanti.dylib');
assert.ok(makefileSrc.includes('-framework CoreFoundation'), 'Makefile must link -framework CoreFoundation');
assert.ok(makefileSrc.includes('-framework CoreGraphics'), 'Makefile must link -framework CoreGraphics');
assert.ok(makefileSrc.includes('-framework QuartzCore'), 'Makefile must link -framework QuartzCore');
assert.ok(makefileSrc.includes('ANTI_NAME    := w00tanti.dylib'), 'Makefile must build w00tanti.dylib');
assert.ok(makefileSrc.includes('LAYOUT_NAME  := W00TLayout.dylib'), 'Makefile must build W00TLayout.dylib');
assert.ok(tweakSrc.includes('#import <QuartzCore/QuartzCore.h>'), 'Tweak.m must import QuartzCore.h');
assert.ok(!tweakSrc.includes('#import <Security/Security.h>'), 'Tweak.m should not import Security.h after split');
assert.ok(!tweakSrc.includes('MCINetworkAccessTokenInvalidNotification'), 'Tweak.m should not contain anti-kick code after split');
assert.ok(antiSrc.includes('#import <Security/Security.h>'), 'w00tanti.m must import Security.h');
assert.ok(antiSrc.includes('#import <CoreFoundation/CoreFoundation.h>'), 'w00tanti.m must import CoreFoundation.h');
assert.ok(!antiSrc.includes('MSGMessageListViewController'), 'w00tanti.m should stay free of chat UI hooks');

const initSel =
  'initWithMailbox:threadQueryKey:threadModel:threadEntryPoint:participants:threadTheme:' +
  'capabilities:threadViewModelMap:mediaManager:mediaUploadHandler:backgroundTaskManager:' +
  'messageSource:threadSessionIdentifier:initialMessageId:disableReadReceipts:' +
  'metricContextsContainer:platformFoAContext:isOmnipickerPreview:parentViewHeight:' +
  'attributionIDV2:composerSendBlock:composerFillBlock:minPrimarySortKeyLimit:' +
  'maxPrimarySortKeyLimit:hideNullStateHeader:shouldHideIcebreakerOnLaunch:' +
  'shouldHideMessagingLoadingIndicator:minMessageTimestampMsFilter:threadNavigationData:' +
  'analyticsModule:shouldDisableInitialMessageReply:jumpToOldestUnread:';

assert.equal((initSel.match(/:/g) || []).length, 32, 'Expected 32 colon parameters in initSel');

const sharedChatIvars = [
  ['MSGMessageListViewController', '_disableReadReceipts', 'B'],
  ['MSGMessageListViewController', '_scrollTarget', '@"MSGScrollTarget"'],
  ['MSGMessageListViewController', '_messageIslandId', '@"NSString"'],
  ['MSGMessageListViewController', '_collectionView', '@"MSGMessageListCollectionView"'],
  ['MSGMessageListViewController', '_layout', '@"MSGMessageListCollectionViewLayout"'],
  ['MSGThreadViewController', '_messageListViewController', '@"MSGMessageListViewController"'],
  ['MSGThreadViewController', '_threadView', '@"MSGThreadView"'],
  ['MSGThreadViewController', '_navBarManager', '@"MSGThreadViewNavBarManager"'],
  ['MSGThreadViewController', '_themeManager', '@"MSGThreadViewThemeManager"'],
  ['MSGThreadViewController', '_threadQueryKey', '@"LSThreadQueryKey"'],
  ['MSGThreadView', '_backgroundView', '@"UIView"'],
  ['MSGThreadThemeBackgroundView', '_themeForceUpdate', 'B'],
  ['MSGThreadViewThemeManager', '_themeCacheKey', '@"NSObject<NSCopying>"'],
  ['MSGThreadViewThemeManager', '_navigationBarThemeSet', 'B'],
  ['MSGThreadTheme', '_appTheme', '@"MDSTheme"'],
  ['MDSNavigationChildContainerViewController', '_blurView', '@"UIVisualEffectView"'],
  ['MDSNavigationChildContainerViewController', '_colorOverlayView', '@"UIView"'],
  ['MDSNavigationChildContainerViewController', '_childViewController', '@"UIViewController"'],
  ['MDSNavigationChildContainerViewController', '_horizontalBar', '@"MDSNavigationBarView"'],
  ['MDSNavigationBarView', '_backBarButtonItemView', '@"MSGBarButtonItemView"'],
  ['MDSNavigationBarView', '_leftBarButtonItemsStack', '@"UIStackView"'],
  ['MDSNavigationBarView', '_rightBarButtonItemsStack', '@"UIStackView"'],
  ['MDSNavigationBarView', '_customTitleView', '@"UIView"'],
  ['MDSNavigationBarView', '_titleLabel', '@"UILabel"'],
  ['MSGNavigationThreadViewTitleView', '_backButton', '@"UIButton"'],
  ['MSGNavigationThreadViewTitleView', '_avatarView', '@"MDSAvatarView"'],
  ['MSGNavigationThreadViewTitleView', '_titleLabel', '@"MDSLabel"'],
  ['MSGNavigationThreadViewTitleView', '_subtitleLabel', '@"MDSLabel"'],
  ['MSGNavigationThreadViewTitleView', '_subtitleLabelView', '@"UIStackView"'],
  ['MSGNavigationThreadViewTitleView', '_barButtonStackView', '@"UIStackView"'],
];

const sharedChatMethods = [
  ['-', 'MSGMessageListViewController', initSel, '@240@0:8@16@24@32i40@44@52@60@68@76@84@92Q100@108@116B124@128@136B144d148@156@?164@?172q180q188B196B200B204@208@216@224B232B236'],
  ['-', 'MSGMessageListViewController', 'viewDidLoad', 'v16@0:8'],
  ['-', 'MSGMessageListViewController', 'viewWillAppear:', 'v20@0:8B16'],
  ['-', 'MSGMessageListViewController', 'viewDidAppear:', 'v20@0:8B16'],
  ['-', 'MSGMessageListViewController', 'setThreadModel:', 'v24@0:8@16'],
  ['-', 'MSGMessageListViewController', '_handleApplicationDidBecomeActive:', 'v24@0:8@16'],
  ['-', 'MSGMessageListViewController', '_handleWindowDidBecomeHidden:', 'v24@0:8@16'],
  ['-', 'MSGMessageListViewController', '_listDidUpdateWithOldViewModels:newViewModels:diffingResult:', 'v40@0:8@16@24@32'],
  ['-', 'MSGMessageListViewController', 'scrollViewWillBeginDragging:', 'v24@0:8@16'],
  ['-', 'MSGThreadViewUserScopedPlugin', 'MSGThreadViewControllerProvider_MSGShowThreadViewControllerInstance:', 'v24@0:8@16'],
  ['-', 'MSGThreadViewController', 'viewOptions', '@16@0:8'],
  // Part 3: Per-chat light/dark toggle + header button
  ['-', 'MSGThreadViewThemeManager', 'applyThemeUpdate:threadView:titleViewLoaderItem:sideswipePillView:viewController:', 'v56@0:8@16@24@32@40@48'],
  ['-', 'MSGThreadViewNavBarManager', 'delegate', '@16@0:8'],
  ['-', 'MSGThreadViewNavBarManager', 'titleViewRendererLoader', '@16@0:8'],
  ['-', 'MSGThreadViewNavBarManager', 'updateRightBarButtonItems', 'v16@0:8'],
  ['-', 'MSGThreadViewNavBarManager', '_forwardRightBarButtonViews:', 'v24@0:8@16'],
  ['-', 'MSGThreadNavigationTitleViewDefaultRenderer', 'setRightBarButtons:toView:', 'v32@0:8@16@24'],
  ['-', 'MSGThreadTheme', 'initWithThreadTheme:appTheme:location:mailbox:', '@48@0:8@16@24q32@40'],
  ['-', 'MSGThreadTheme', '_updateThemeOptionIfNecessary:', 'v24@0:8@16'],
  ['-', 'MSGThreadTheme', '_keyboardAppearance', 'q16@0:8'],
  ['-', 'MSGThreadView', 'composerView', '@16@0:8'],
  ['-', 'MDSTheme', 'themeOption', 'q16@0:8'],
  ['-', 'LSThreadTheme', 'initWithCacheKey:defaultVariant:variantsByColorMode:variantsByHash:themeVariantsList:enableHashing:darkTestEnabled:shouldRegenerateOnPayloadChange:payload:defaultChromeAccentEligible:', '@80@0:8@16@24@32@40@48B56B60B64@68B76'],
  ['-', 'LSThreadQueryKey', 'threadKeyOrClientThreadPK', 'q16@0:8'],
  // Part 3: Fullscreen transparent header + readable shadows
  ['-', 'MDSNavigationChildContainerViewController', 'viewDidLayoutSubviews', 'v16@0:8'],
  ['-', 'MDSNavigationChildContainerViewController', 'setNavigationBarBlurViewHidden:', 'v20@0:8B16'],
  ['-', 'MDSNavigationChildContainerViewController', 'refreshCurrentNavigationItemStyleConfiguration', 'v16@0:8'],
  ['-', 'MDSNavigationBar', 'layoutSubviews', 'v16@0:8'],
  ['-', 'MDSNavigationBar', 'disableBlurEffect', 'B16@0:8'],
  ['-', 'MDSNavigationBar', 'setDisableBlurEffect:', 'v20@0:8B16'],
  ['-', 'MSGThreadViewController', 'viewWillAppear:', 'v20@0:8B16'],
  ['-', 'MSGThreadViewController', 'viewDidLayoutSubviews', 'v16@0:8'],
  ['-', 'MSGThreadViewController', 'viewWillDisappear:', 'v20@0:8B16'],
  ['-', 'MSGNavigationThreadViewTitleView', 'layoutSubviews', 'v16@0:8'],
  ['-', 'MSGNavigationThreadViewTitleView', 'tintColorDidChange', 'v16@0:8'],
  ['-', 'LSComposerViewController', 'textViewDidChange:', 'v24@0:8@16'],
];

const sharedFXMethods = [
  ['-', 'FXAccessLibrary', 'fetch:completion:', 'v32@0:8@16@?24'],
  ['-', 'FXAccessLibrary', 'fetch:', '{FXFetchRequestResult=@@}24@0:8@16'],
  ['-', 'FXAccessLibrary', 'save:completion:', 'v32@0:8@16@?24'],
  ['-', 'FXAccessLibrary', 'remove:completion:', 'v32@0:8@16@?24'],
  ['-', 'FXFetchRequest', 'callerContext', '@16@0:8'],
  ['-', 'FXFetchRequest', 'query', '@16@0:8'],
  ['-', 'FXFetchRequest', 'logData', '@16@0:8'],
  ['-', 'FXSaveRequest', 'query', '@16@0:8'],
  ['-', 'FXSaveRequest', 'itemBuilder', '@?16@0:8'],
  ['-', 'FXRemoveRequest', 'logData', '@16@0:8'],
  ['-', 'FXRemoveRequest', 'query', '@16@0:8'],
  ['-', 'FXAccessLibraryLogData', 'logLocation', '@16@0:8'],
  ['-', 'FXAccountRequestQuery', 'targetUserID', '@16@0:8'],
  ['-', 'FXAccountRequestQuery', 'credentialSource', 'q16@0:8'],
  ['-', 'FXAccountKeychainQuery', 'accessGroup', '@16@0:8'],
  ['-', 'FXDeviceKeychainQuery', 'accessGroup', '@16@0:8'],
  ['-', 'FBKeychainMultiItemController', 'accessGroup', '@16@0:8'],
  ['-', 'FXAccountItem', 'initWithUserID:authToken:appSource:credentialSource:', '@48@0:8@16@24q32q40'],
  ['-', 'FXAccountItem', 'userID', '@16@0:8'],
  ['-', 'FXAccountItem', 'authToken', '@16@0:8'],
  ['-', 'FXAccountItem', 'appSource', 'q16@0:8'],
  ['-', 'FXAccountItem', 'credentialSource', 'q16@0:8'],
  ['-', 'FXAccountItem', 'genericData', '@16@0:8'],
  ['-', 'FXAccountItem', 'savedSource', '@16@0:8'],
  ['-', 'FXAccountItem', 'setSavedSource:', 'v24@0:8@16'],
  ['-', 'FXAccountItem', 'joinGenericDataWithDict:', 'v24@0:8@16'],
];

const messengerEngineOnlyMethods = [
  ['+', 'LSKeychainCommon', 'queryForAccessGroup:service:', '@32@0:8@16@24'],
  ['+', 'LSKeychainCommon', 'readQueryForAccessGroup:service:', '@32@0:8@16@24'],
  ['+', 'LSKeychainCommon', 'deleteItemWithAccessGroup:service:', 'i32@0:8@16@24'],
  ['+', 'MSGDeviceEncryptionKeychainUtils', 'keychainControllerWithUserID:', '@24@0:8@16'],
];

const sharedLSEngineMethods = [
  ['-', 'LSCachedCredentialsPersister', 'initWithKeychainController:availability:', '@32@0:8@16Q24'],
  ['-', 'LSCachedCredentialsPersister', 'clearCachedCredentialsWithCompletion:', 'v24@0:8@?16'],
  ['-', 'LSKeychainItemController', 'serviceID', '@16@0:8'],
  ['-', 'LSKeychainItemController', 'userID', '@16@0:8'],
  ['-', 'LSKeychainItemController', 'accessGroup', '@16@0:8'],
  ['-', 'LSKeychainItemController', 'loadItem:', '@24@0:8^@16'],
  ['-', 'LSKeychainItemController', 'loadItemWithTargetQueue:onSuccess:onError:', 'v40@0:8@16@?24@?32'],
  ['-', 'LSKeychainItemController', 'createItem:error:', 'B32@0:8@16^@24'],
  ['-', 'LSKeychainItemController', 'createItem:withTargetQueue:onSuccess:onError:', 'v48@0:8@16@24@?32@?40'],
  ['-', 'LSKeychainItemController', 'saveItem:error:', 'B32@0:8@16^@24'],
  ['-', 'LSKeychainItemController', 'saveItem:withTargetQueue:onSuccess:onError:', 'v48@0:8@16@24@?32@?40'],
  ['-', 'LSKeychainItemController', 'updateItem:error:', 'B32@0:8@?16^@24'],
  ['-', 'LSKeychainItemController', 'updateItem:withTargetQueue:onSuccess:onError:', 'v48@0:8@?16@24@?32@?40'],
  ['-', 'LSKeychainItemController', 'removeItem:', 'B24@0:8^@16'],
  ['-', 'LSKeychainItemController', 'removeItemWithTargetQueue:onSuccess:onError:', 'v40@0:8@16@?24@?32'],
  ['-', 'LSKeychainMultiItemController', 'serviceID', '@16@0:8'],
  ['-', 'LSKeychainMultiItemController', 'accessGroup', '@16@0:8'],
  ['-', 'LSKeychainMultiItemController', 'loadItemsWithTargetQueue:onSuccess:onError:', 'v40@0:8@16@?24@?32'],
  ['-', 'LSKeychainItem', 'initWithServiceID:userID:secretValue:accessibleAttr:isSynchronizable:genericData:', '@60@0:8@16@24@32@40B48@52'],
  ['-', 'LSKeychainItem', 'copyWithAccessibleAttr:', '@24@0:8@16'],
  ['-', 'LSKeychainItem', 'userID', '@16@0:8'],
  ['-', 'LSKeychainItem', 'secretValue', '@16@0:8'],
  ['-', 'LSKeychainItem', 'accessibleAttr', '@16@0:8'],
  ['-', 'LSKeychainItem', 'isSynchronizable', 'B16@0:8'],
  ['-', 'LSKeychainItem', 'genericData', '@16@0:8'],
  ['+', '_TtC14LightSpeedAuth14LSAuthSettings', 'readStringForKey:defaultValue:', '@32@0:8@16@24'],
  ['+', '_TtC14LightSpeedAuth14LSAuthSettings', 'writeString:forKey:', 'v32@0:8@16@24'],
];

const sharedFBKeychainMethods = [
  ['-', 'FBKeychainItemController', 'serviceID', '@16@0:8'],
  ['-', 'FBKeychainItemController', 'userID', '@16@0:8'],
  ['-', 'FBKeychainItemController', 'accessGroup', '@16@0:8'],
  ['-', 'FBKeychainItemController', 'loadItem:', '@24@0:8^@16'],
  ['-', 'FBKeychainItemController', 'loadItemWithTargetQueue:onSuccess:onError:', 'v40@0:8@16@?24@?32'],
  ['-', 'FBKeychainItemController', 'createItem:error:', 'B32@0:8@16^@24'],
  ['-', 'FBKeychainItemController', 'createItem:withTargetQueue:onSuccess:onError:', 'v48@0:8@16@24@?32@?40'],
  ['-', 'FBKeychainItemController', 'saveItem:error:', 'B32@0:8@16^@24'],
  ['-', 'FBKeychainItemController', 'saveItem:withTargetQueue:onSuccess:onError:', 'v48@0:8@16@24@?32@?40'],
  ['-', 'FBKeychainItemController', 'updateItem:error:', 'B32@0:8@?16^@24'],
  ['-', 'FBKeychainItemController', 'updateItem:withTargetQueue:onSuccess:onError:', 'v48@0:8@?16@24@?32@?40'],
  ['-', 'FBKeychainItemController', 'removeItem:', 'B24@0:8^@16'],
  ['-', 'FBKeychainItemController', 'removeItemWithTargetQueue:onSuccess:onError:', 'v40@0:8@16@?24@?32'],
  ['-', 'FBKeychainItem', 'initWithServiceID:userID:secretValue:accessibleAttr:synchronizableAttr:genericData:', '@64@0:8@16@24@32^v40^v48@56'],
  ['-', 'FBKeychainItem', 'copyWithAccessibleAttr:', '@24@0:8^v16'],
  ['-', 'FBKeychainItem', 'userID', '@16@0:8'],
  ['-', 'FBKeychainItem', 'secretValue', '@16@0:8'],
  ['-', 'FBKeychainItem', 'accessibleAttr', '^v16@0:8'],
  ['-', 'FBKeychainItem', 'synchronizableAttr', '^v16@0:8'],
  ['-', 'FBKeychainItem', 'genericData', '@16@0:8'],
];

const messengerOnlyMethods = [
  ['-', 'MSGMessageListCollectionViewLayout', 'setFirstLayoutAnchorTopVisibleItemIndex:', 'v24@0:8@16'],
  ['-', 'LSAppDelegate', 'handleLogOutWithMailbox:entryPoint:shouldRetainSession:passwordlessLoginEnrolled:completion:', 'v48@0:8@16Q24B32B36@?40'],
  ['-', 'LSAppDelegate', 'handleSwitchAccountForCAAWithMailbox:entryPoint:shouldRetainSession:parentVC:response:loginSource:', 'v60@0:8@16Q24B32@36@44@52'],
  ['-', 'LSAppDelegate', 'handleLogoutAndLaunchMSplitRegistrationWithMailbox:entryPoint:msplitCreatorNonce:', 'v40@0:8@16Q24@32'],
  ['-', 'LSAppDelegate', '_logOutDifferentActiveUserBeforeCAAPostLoginWithAuthData:completion:', 'v32@0:8@16@?24'],
  ['-', 'LSAppDelegate', 'handleLoadAuthDataForSwitchAccountWithDeviceID:familyDeviceID:machineID:userID:completion:completionContext:', 'v60@0:8@16@24@32@40@?48i56'],
  ['-', 'LSAppDelegate', 'handlePostLoginForSwitchAccountWithAuthData:userStorageKey:previousUserStorageKey:dismissLoadingToastBlock:backgroundAccountSwitchContext:', 'v56@0:8@16@24@32@?40@48'],
  ['-', 'LSAppDelegate', 'stageUnifiedAccountSwitchContinuation:', 'B24@0:8@16'],
  ['-', 'LSAppDelegate', 'postLoginFlowDidRequestToPresentApplicationWindow:didSwitchAccount:withCompletion:', 'v36@0:8@16B24@?28'],
  ['-', 'LSAppDelegate', '_completeLogin:authDataContext:authData:didSwitchAccount:dependencies:withCompletion:', 'v60@0:8@16@24@32B40@44@?52'],
  ['-', 'LSAppDelegate', 'authStorage:willInvalidateAccessToken:', 'v32@0:8@16@24'],
  ['-', 'LSAppDelegate', 'authStorage:didInvalidateAccessToken:authStorageAccountType:', 'v40@0:8@16@24q32'],
  ['-', 'LSAppDelegate', 'presentLoginWindowWithReason:', 'v24@0:8@16'],
  ['-', 'MSGSwitchAccountAuthenticator', 'authenticateViaSSOWithAuthData:authSession:loginSource:successBlock:failureBlock:', 'v56@0:8@16@24@32@?40@?48'],
  ['-', 'MSGSwitchAccountAuthenticator', 'authenticateViaDBLWithAuthData:authSession:loginSource:userId:nonce:currentLoggedInUserId:successBlock:failureBlock:', 'v80@0:8@16@24@32q40@48@56@?64@?72'],
  ['-', '_TtC37MSGSwitchAccountPrefetchAuthenticator37MSGSwitchAccountPrefetchAuthenticator', 'authenticateViaSSOWithAuthData:authSession:loginSource:successBlock:failureBlock:', 'v56@0:8@16@24@32@?40@?48'],
  ['-', '_TtC37MSGSwitchAccountPrefetchAuthenticator37MSGSwitchAccountPrefetchAuthenticator', 'authenticateViaDBLWithAuthData:authSession:loginSource:userId:nonce:currentLoggedInUserId:successBlock:failureBlock:', 'v80@0:8@16@24@32q40@48@56@?64@?72'],
  ['-', '_TtC36MSGSwitchAccountUnifiedAuthenticator36MSGSwitchAccountUnifiedAuthenticator', 'authenticateViaSSOWithAuthData:authSession:loginSource:successBlock:failureBlock:', 'v56@0:8@16@24@32@?40@?48'],
  ['-', '_TtC36MSGSwitchAccountUnifiedAuthenticator36MSGSwitchAccountUnifiedAuthenticator', 'authenticateViaDBLWithAuthData:authSession:loginSource:userId:nonce:currentLoggedInUserId:successBlock:failureBlock:', 'v80@0:8@16@24@32q40@48@56@?64@?72'],
  ['+', 'MSGDeviceEncryptionKeyGeneration', '_generateDeviceEncryptionKey', '@16@0:8'],
  ['+', 'MSGDeviceEncryptionKeyGeneration', 'generateNewDeviceKeyWithDefaults:userStorageKey:userID:', '@40@0:8@16@24@32'],
];

const facebookSessionMethods = [
  ['-', 'FBCachedCredentialsPersister', 'initWithKeychainController:availability:', '@32@0:8@16Q24'],
  ['-', 'FBAPISessionStore', 'initWithAppGroup:', '@24@0:8@16'],
  ['-', 'FBAPISessionStore', 'resetSessionStore', 'v16@0:8'],
  ['-', 'FBAPISessionStore', 'reloadSessionStoreIfWasLocked', 'v16@0:8'],
  ['-', 'FBAPISessionStore', 'sessionKeychainWasLocked', 'B16@0:8'],
  ['-', 'FBAPISessionStore', 'loggedInUserFBID', '@16@0:8'],
  ['-', 'FBAPISessionStore', 'accessToken', '@16@0:8'],
  ['-', 'FBAPISessionStore', 'completedLoginWithProfile:userStorageServerKey:httpCookies:actingViewerInfo:delegatePageViewerInfo:underlyingAccountUser:analyticsClaim:', 'v72@0:8@16@24@32@40@48@56@64'],
  ['-', 'FBAPISessionStore', 'completedSwitchProfileWithProfile:userStorageServerKey:httpCookies:actingViewerInfo:delegatePageViewerInfo:underlyingAccountUser:analyticsClaim:didLogin:', 'v76@0:8@16@24@32@40@48@56@64B72'],
  ['-', 'FBAPISessionLoginUUIDManager', 'doesLoginUUIDMatchUserDefaults:', 'B24@0:8@16'],
  ['-', 'FBAPISessionLoginUUIDManager', 'persistLoginUUIDToUserDefaults:', 'v24@0:8@16'],
  ['-', 'FBAPISessionLoginUUIDManager', 'clearLoginUUIDFromUserDefaults', 'v16@0:8'],
  ['-', 'FBAPISessionLoggedInUserIDCache', 'deleteLoggedInUserIDFromCache', 'v16@0:8'],
  ['-', 'FBAPISessionHTTPCookiesManager', 'deletePersistedHTTPCookies', 'v16@0:8'],
  ['-', 'FBLogoutViewController', 'initWithAccessToken:logoutReason:logoutSource:session:logoutSuccessfulBlock:', '@56@0:8@16@24Q32@40@?48'],
  ['-', 'FBLogoutViewController', 'initWithAccessToken:logoutReason:logoutSource:session:logoutSuccessfulBlock:targetProfileName:targetProfilePicUrl:', '@72@0:8@16@24Q32@40@?48@56@64'],
  ['-', 'FBAppSessionLoginHelper', 'initWithAPISessionStore:rootWindow:application:delegate:', '@48@0:8@16@24@32@40'],
  ['-', 'FBAppSessionLoginHelper', 'presentLoginUIFromRootWindow', 'v16@0:8'],
  ['-', 'FBAppSessionLoginHelper', '_performLoginInBackground:', 'v20@0:8B16'],
  ['-', 'FBAppSessionLoginHelper', 'performSwitchUserWithContext:', 'v24@0:8@16'],
  ['-', 'FBAppSessionLoginHelper', 'queryUserSwitchWithContext:horizontalSwitchLoggingData:userSession:', 'v40@0:8@16@24@32'],
  ['-', 'FBAppSessionLoginHelper', 'loginUserWithProfileSwitchParameters:didReactivateCachedUserSession:', 'v28@0:8@16B24'],
  ['-', 'FBAppSessionLoginHelper', 'loginUserWithMetaAccount:metaToken:profileID:profileToken:claim:didReactivateCachedUserSession:', 'v60@0:8@16@24@32@40@48B56'],
  ['-', 'FBAppSessionLoginHelper', 'loginNewlyRegisteredUser:nonce:ssoServerRequestId:', 'v40@0:8@16@24@32'],
];

const facebookMainMethods = [
  ['-', 'FBLegacyAppSessionController', '_handleInvalidAccessToken:', 'v24@0:8@16'],
];

const sharedAuthUtilsMethods = [
  ['+', 'LSAuthStorageUtils', 'isMissingExpectedUUIDInUserDefaults:', 'B20@0:8B16'],
];

const layoutFacebook591Methods = [
  ['-', 'FBMobileConfigContextObjcImpl', 'getBool:', 'B24@0:8{mc_bool_param_t=Q}16'],
  ['-', 'FBMobileConfigContextObjcImpl', 'getBool:withDefault:', 'B28@0:8{mc_bool_param_t=Q}16B24'],
  ['-', 'FBMobileConfigContextObjcImpl', 'getBool:withOptions:', 'B32@0:8{mc_bool_param_t=Q}16@24'],
  ['-', 'FBMobileConfigContextObjcImpl', 'getBool:withOptions:withDefault:', 'B36@0:8{mc_bool_param_t=Q}16@24B32'],
  ['-', 'FBMobileConfigContextObjcImpl', 'getInt64:', 'q24@0:8{mc_long_param_t=Q}16'],
  ['-', 'FBMobileConfigContextObjcImpl', 'getInt64:withDefault:', 'q32@0:8{mc_long_param_t=Q}16q24'],
  ['-', 'FBMobileConfigContextObjcImpl', 'getInt64:withOptions:', 'q32@0:8{mc_long_param_t=Q}16@24'],
  ['-', 'FBMobileConfigContextObjcImpl', 'getInt64:withOptions:withDefault:', 'q40@0:8{mc_long_param_t=Q}16@24q32'],
  ['-', 'FBTabBarAndContentView', 'layoutSubviews', 'v16@0:8'],
  ['-', 'FBTabBarAndContentView', 'setIsTabBarFloating:animated:', 'v24@0:8B16B20'],
  ['-', 'FBTabBarAndContentView', 'isTabBarFloating', 'B16@0:8'],
  ['-', 'FBTabBarAndContentView', 'tabBarContainerView', '@16@0:8'],
  ['-', 'FBTabBarFloatableContainerView', 'isFloating', 'B16@0:8'],
  ['-', 'FBTabBarFloatableContainerView', 'setIsFloating:animated:', 'v24@0:8B16B20'],
  ['-', 'FBTabBar', 'isFloating', 'B16@0:8'],
  ['-', 'FBTabBar', 'setIsFloating:', 'v20@0:8B16'],
  ['-', 'FBTabBar', '_selectedColor', '@16@0:8'],
  ['-', 'FBFloatingTabBar', 'isFloating', 'B16@0:8'],
  ['-', 'FBFloatingTabBar', 'setIsFloating:', 'v20@0:8B16'],
  ['-', 'FBFloatingTabBar', 'useAccentSelectionColor', 'B16@0:8'],
  ['-', 'FBFloatingTabBar', 'setUseAccentSelectionColor:', 'v20@0:8B16'],
  ['-', '_TtC22FBFloatingTabBarConfig22FBFloatingTabBarConfig', 'enableSearchTab', 'B16@0:8'],
  ['-', '_TtC22FBFloatingTabBarConfig22FBFloatingTabBarConfig', 'containerStyleRawValue', 'q16@0:8'],
  ['-', 'FBProfileViewController', 'viewDidAppear:', 'v20@0:8B16'],
  ['+', 'FBProfileDataFetchQueryBuilder', 'initInfoPtr', 'r^{FBGraphQLQueryCodegenInitInfo}16@0:8'],
  ['+', 'FBProfileTabHomeQueryBuilder', 'initInfoPtr', 'r^{FBGraphQLQueryCodegenInitInfo}16@0:8'],
  ['+', 'FBGraphQLQueryBuilder', 'resolveInstanceMethod:', 'B24@0:8:16'],
  ['-', 'FBGraphQLQueryBuilder', 'setParameterValue:atIndex:', 'v32@0:8@16Q24'],
];

const profileOptions = [
  ['FBProfileDataFetchQueryBuilder', 'setUseBloksComponents:'],
  ['FBProfileDataFetchQueryBuilder', 'setEnableBloksCoverArea:'],
  ['FBProfileDataFetchQueryBuilder', 'setEnableBloksProfilePeopleSummary:'],
  ['FBProfileTabHomeQueryBuilder', 'setUseBloksComponents:'],
];

const layoutFacebook591Ivars = [
  ['FBTabBarAndContentView', '_tabBar', '@"UIView<FBTabBarDecorating>"'],
];

const layoutConfigExports = [
  ['_fbios_liquid_glass_sessionless', [[0x0041, [0, 1]]]],
  ['_fbios_navigation_floating_tab_bar', [
    [0x0101, [0, 2, 8, 0x16, 0x82, 0x83, 0x84, 0x85, 0x86, 0x89, 0x90, 0x94, 0xa5, 0xa6, 0xa7, 0xb7, 0xbc]],
    [0x0102, [0xbb]],
  ]],
];

function checkIvars(label, classMap, ivarSpecs) {
  for (const [cls, ivar, expectedType] of ivarSpecs) {
    assert.ok(tweakSrc.includes(`"${ivar}"`), `Tweak.m missing ivar ref ${ivar}`);
    const c = classMap.get(cls);
    assert.ok(c, `[${label}] Class ${cls} missing`);
    assert.equal(c.ivars.get(ivar), expectedType, `[${label}] Ivar ${cls}.${ivar} type mismatch`);
  }
}

function checkMethods(label, classMap, specs, verifiedSels) {
  for (const [kind, cls, sel, expectedEncoding] of specs) {
    const c = classMap.get(cls);
    assert.ok(c, `[${label}] Class ${cls} missing`);
    const table = kind === '+' ? c.classMethods : c.methods;
    assert.equal(table.get(sel), expectedEncoding, `[${label}] Method ${kind}[${cls} ${sel}] encoding mismatch`);
    verifiedSels.add(sel);
  }
}

const verifiedSels = new Set();
let totalMethodChecks = 0;

// 1) Verify Messenger 591 IPA
if (!LAYOUT_ONLY) {
const msgr = extractEntries(MESSENGER_IPA, [
  ['Payload/Messenger.app/Frameworks/LightSpeedCore.framework/LightSpeedCore', 'LightSpeedCore'],
  ['Payload/Messenger.app/Frameworks/LightSpeedEngine.framework/LightSpeedEngine', 'LightSpeedEngine'],
]);
try {
  const core = parseObjCIndex(msgr.outPaths.LightSpeedCore);
  const engine = parseObjCIndex(msgr.outPaths.LightSpeedEngine);

  checkIvars('Messenger/LightSpeedCore', core.classes, sharedChatIvars);
  const msgrCoreSpecs = [...sharedChatMethods, ...sharedFXMethods, ...sharedAuthUtilsMethods, ...messengerOnlyMethods];
  const msgrEngineSpecs = [...sharedLSEngineMethods, ...sharedFBKeychainMethods, ...messengerEngineOnlyMethods];
  checkMethods('Messenger/LightSpeedCore', core.classes, msgrCoreSpecs, verifiedSels);
  checkMethods('Messenger/LightSpeedEngine', engine.classes, msgrEngineSpecs, verifiedSels);
  totalMethodChecks += msgrCoreSpecs.length + msgrEngineSpecs.length;

  for (const notif of ['MCINetworkAccessTokenInvalidNotification', 'MCINetworkMQTTInvalidSessionNotification']) {
    assert.ok(engine.latin1.includes(notif), `Messenger missing notification ${notif}`);
    assert.ok(antiSrc.includes(`@"${notif}"`), `w00tanti.m missing notification ${notif}`);
  }
  for (const sym of [
    '_MCINetworkSessionPostNotification',
    '_MCINotificationCenterPostNotification',
    '_MCISessionedNotificationCenterPostNotification',
    '_MBINotificationInternalCallback',
    '__MBISessionedNotificationInternalCallback',
  ]) {
    assert.ok(engine.exports.has(sym), `Messenger LightSpeedEngine missing export ${sym}`);
    assert.ok(antiSrc.includes(`"${sym}"`), `w00tanti.m missing Msys symbol ${sym}`);
  }
} finally {
  fs.rmSync(msgr.tmpDir, { recursive: true, force: true });
}

// 2) Verify Facebook 588.1.0 IPA
const fb = extractEntries(FACEBOOK_IPA, [
  ['Payload/Facebook.app/Facebook', 'Facebook'],
  ['Payload/Facebook.app/Frameworks/FBSharedFramework.framework/FBSharedFramework', 'FBSharedFramework'],
  ['Payload/Facebook.app/Frameworks/FBCameraFramework.framework/FBCameraFramework', 'FBCameraFramework'],
]);
try {
  const mainBin = parseObjCIndex(fb.outPaths.Facebook);
  const shared = parseObjCIndex(fb.outPaths.FBSharedFramework);
  const camera = parseObjCIndex(fb.outPaths.FBCameraFramework);

  checkIvars('Facebook/FBCameraFramework', camera.classes, sharedChatIvars);
  const fbCameraSpecs = [...sharedChatMethods, ...sharedAuthUtilsMethods];
  const fbSharedSpecs = [...sharedFXMethods, ...sharedLSEngineMethods, ...sharedFBKeychainMethods, ...facebookSessionMethods];
  checkMethods('Facebook/FBCameraFramework', camera.classes, fbCameraSpecs, verifiedSels);
  checkMethods('Facebook/FBSharedFramework', shared.classes, fbSharedSpecs, verifiedSels);
  checkMethods('Facebook/Facebook', mainBin.classes, facebookMainMethods, verifiedSels);
  totalMethodChecks += fbCameraSpecs.length + fbSharedSpecs.length + facebookMainMethods.length;

  for (const notif of [
    'MCINetworkAccessTokenInvalidNotification',
    'MCINetworkMQTTInvalidSessionNotification',
    'FBInvalidAccessTokenErrorNotification',
  ]) {
    assert.ok(shared.latin1.includes(notif), `Facebook FBSharedFramework missing notification ${notif}`);
    assert.ok(antiSrc.includes(`@"${notif}"`), `w00tanti.m missing notification ${notif}`);
  }
  for (const sym of [
    '_MCISessionedNotificationCenterPostNotification',
    '_MBINotificationInternalCallback',
    '__MBISessionedNotificationInternalCallback',
  ]) {
    assert.ok(shared.exports.has(sym), `Facebook FBSharedFramework missing export ${sym}`);
    assert.ok(antiSrc.includes(`"${sym}"`), `w00tanti.m missing Msys symbol ${sym}`);
  }
} finally {
  fs.rmSync(fb.tmpDir, { recursive: true, force: true });
}
}

// 3) Verify W00TLayout.m against Facebook-PV.ipa (591.0.0.56.71) or extracted FBSharedFramework binary
let layoutHookCount = 0;
if (!ANTI_ONLY) {
assert.ok(fs.existsSync(FACEBOOK_PV_IPA), `Missing Facebook-PV IPA or FBSharedFramework binary: ${FACEBOOK_PV_IPA}`);
{
  const isRawBin = !FACEBOOK_PV_IPA.toLowerCase().endsWith('.ipa');
  const fbpv = isRawBin
    ? { tmpDir: null, outPaths: { FBSharedFramework: FACEBOOK_PV_IPA } }
    : extractEntries(FACEBOOK_PV_IPA, [
        ['Payload/Facebook.app/Frameworks/FBSharedFramework.framework/FBSharedFramework', 'FBSharedFramework'],
      ]);
  try {
    const pvShared = parseObjCIndex(fbpv.outPaths.FBSharedFramework);
    checkMethods('Facebook-PV/FBSharedFramework', pvShared.classes, layoutFacebook591Methods, verifiedSels);
    totalMethodChecks += layoutFacebook591Methods.length;
    for (const [cls, ivar, expectedType] of layoutFacebook591Ivars) {
      assert.ok(layoutSrc.includes(`"${ivar}"`), `W00TLayout.m missing ivar ref ${ivar}`);
      const c = pvShared.classes.get(cls);
      assert.ok(c, `[Facebook-PV/FBSharedFramework] Class ${cls} missing`);
      assert.equal(c.ivars.get(ivar), expectedType, `[Facebook-PV/FBSharedFramework] Ivar ${cls}.${ivar} type mismatch`);
    }
    assert.ok(pvShared.exports.has('_METAOverrideLiquidGlassSetEnabled'), 'Facebook-PV missing _METAOverrideLiquidGlassSetEnabled');

    // The group ID and array positions differ between Facebook 588 and 591.
    // Match parameter IDs and types within the group used by the installed build.
    for (const [sym, groups] of layoutConfigExports) {
      const vm = pvShared.exports.get(sym);
      assert.ok(vm, `Facebook-PV FBSharedFramework missing export ${sym}`);
      const fo = pvShared.vmToOff(vm);
      assert.ok(fo >= 0, `Invalid file offset for export ${sym}`);
      const first = pvShared.buf.readBigUInt64LE(fo);
      const cfgId = (first >> 32n) & 0xfffn;
      assert.ok(cfgId && ((first >> 16n) & 0xffffn) === 0n, `Invalid first key for ${sym}`);
      const params = new Map();
      for (let off = fo; off + 8 <= pvShared.buf.length; off += 8) {
        const spec = pvShared.buf.readBigUInt64LE(off);
        if (((spec >> 32n) & 0xfffn) !== cfgId) break;
        params.set(Number((spec >> 16n) & 0xffffn), Number((spec >> 48n) & 0xfffn));
      }
      for (const [unitType, ids] of groups) {
        for (const id of ids) {
          assert.equal(params.get(id), unitType, `Missing or mistyped parameter ${id} in ${sym}`);
        }
      }
      assert.ok(layoutSrc.includes(`"${sym.slice(1)}"`), `W00TLayout.m missing dlsym("${sym.slice(1)}")`);
    }
    const layoutHookRe = /replaceMethodChecked\([^,]+,\s*"([^"]+)",\s*"([^"]+)"/g;
    let lm;
    while ((lm = layoutHookRe.exec(layoutSrc)) !== null) {
      layoutHookCount++;
      assert.ok(verifiedSels.has(lm[1]), `Hooked selector "${lm[1]}" in W00TLayout.m not verified`);
    }
    // Generated setters have selector references but acquire their IMP and type at runtime.
    const optionRe = /\{\s*"(FBProfile\w+QueryBuilder)",\s*"(set\w+:)"/g;
    const options = [...layoutSrc.matchAll(optionRe)].map(([, cls, sel]) => [cls, sel]);
    assert.deepEqual(options, profileOptions, 'Unexpected profile query options in W00TLayout.m');
    for (const [cls, sel] of options) {
      assert.ok(pvShared.latin1.includes(`\0${sel}\0`), `Facebook-PV missing selector for ${cls}.${sel}`);
    }
    // Eight MobileConfig getters, one diagnostics gesture, four tab bar methods, four profile options.
    layoutHookCount += options.length;
    assert.equal(layoutHookCount, 17, `Expected 17 hooks in W00TLayout.m, found ${layoutHookCount}`);
  } finally {
    if (fbpv.tmpDir) fs.rmSync(fbpv.tmpDir, { recursive: true, force: true });
  }
}
}

// 4) Assert every hooked selector across BOTH Tweak.m and w00tanti.m is accounted for
if (LAYOUT_ONLY) {
  console.log(
    `PASS: Verified ${totalMethodChecks} ObjC method/ABI checks, ${layoutFacebook591Ivars.length} layout ivar, ${layoutConfigExports.length} MC export structs, and ${layoutHookCount} W00TLayout hooks against ${path.basename(FACEBOOK_PV_IPA)}`
  );
  process.exit(0);
}
const foundationSels = new Set([
  'postNotification:',
  'postNotificationName:object:userInfo:',
  'initWithSuiteName:',
  'objectForKey:',
  'setObject:forKey:',
  'removeObjectForKey:',
  'containerURLForSecurityApplicationGroupIdentifier:',
]);
const hookRe = /SRLReplace(?:Class)?Method\([^,]+,\s*"([^"]+)"/g;
let m;
let tweakHookCount = 0;
let antiHookCount = 0;
if (!ANTI_ONLY) {
  while ((m = hookRe.exec(tweakSrc)) !== null) {
    tweakHookCount++;
    assert.ok(verifiedSels.has(m[1]), `Hooked selector "${m[1]}" in Tweak.m is not in verified method specs`);
  }
}
while ((m = hookRe.exec(antiSrc)) !== null) {
  antiHookCount++;
  assert.ok(
    verifiedSels.has(m[1]) || foundationSels.has(m[1]),
    `Hooked selector "${m[1]}" in w00tanti.m is not in verified method specs`
  );
}
if (!ANTI_ONLY) {
  assert.ok(tweakHookCount >= 25, `Expected >= 25 chat/UI hooks in Tweak.m, found ${tweakHookCount}`);
}
assert.ok(antiHookCount >= 64, `Expected >= 64 anti-kick hooks in w00tanti.m, found ${antiHookCount}`);

if (ANTI_ONLY) {
  console.log(
    `PASS: Verified ${sharedChatIvars.length}x2 ivars, ${totalMethodChecks} ObjC method/ABI checks, 3 notification names, ${antiHookCount} w00tanti hooks across ${path.basename(MESSENGER_IPA)} & ${path.basename(FACEBOOK_IPA)}`
  );
} else {
  console.log(
    `PASS: Verified ${sharedChatIvars.length}x2 ivars, ${totalMethodChecks} ObjC method/ABI checks, 3 notification names, ${layoutConfigExports.length} MC export structs, ${tweakHookCount} W00TW34K hooks + ${antiHookCount} w00tanti hooks + ${layoutHookCount} W00TLayout hooks across ${path.basename(MESSENGER_IPA)}, ${path.basename(FACEBOOK_IPA)} & ${path.basename(FACEBOOK_PV_IPA)}`
  );
}
