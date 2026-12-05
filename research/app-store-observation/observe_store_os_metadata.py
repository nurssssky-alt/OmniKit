#!/usr/bin/env python3
"""Observe only Apple request host/path and OS-version metadata in appstored."""
import argparse
import json
import time
import frida

JS = r'''
const objc = Process.getModuleByName("libobjc.A.dylib");
const getClass = new NativeFunction(objc.getExportByName("objc_getClass"), "pointer", ["pointer"]);
const registerName = new NativeFunction(objc.getExportByName("sel_registerName"), "pointer", ["pointer"]);
const getMethod = new NativeFunction(objc.getExportByName("class_getInstanceMethod"), "pointer", ["pointer", "pointer"]);
const getImplementation = new NativeFunction(objc.getExportByName("method_getImplementation"), "pointer", ["pointer"]);
const sendObject = new NativeFunction(objc.getExportByName("objc_msgSend"), "pointer", ["pointer", "pointer"]);
const sendObject2 = new NativeFunction(objc.getExportByName("objc_msgSend"), "pointer", ["pointer", "pointer", "pointer"]);
const selector = name => registerName(Memory.allocUtf8String(name));
const hostSelector = selector("host");
const pathSelector = selector("path");
const querySelector = selector("query");
const utf8Selector = selector("UTF8String");
const urlSelector = selector("URL");
const originalRequestSelector = selector("originalRequest");
const currentRequestSelector = selector("currentRequest");
const stringClass = getClass(Memory.allocUtf8String("NSString"));
const stringWithUTF8Selector = selector("stringWithUTF8String:");
const headerValueSelector = selector("valueForHTTPHeaderField:");
const allHeadersSelector = selector("allHTTPHeaderFields");
const allKeysSelector = selector("allKeys");
const bodySelector = selector("HTTPBody");
const bodyStreamSelector = selector("HTTPBodyStream");
const lengthSelector = selector("length");
const bytesSelector = selector("bytes");
const countSelector = selector("count");
const objectAtIndexSelector = selector("objectAtIndex:");
const sendCount = new NativeFunction(objc.getExportByName("objc_msgSend"), "ulong", ["pointer", "pointer"]);
const sendIndex = new NativeFunction(objc.getExportByName("objc_msgSend"), "pointer", ["pointer", "pointer", "ulong"]);
function makeString(text) {
  return sendObject2(stringClass, stringWithUTF8Selector, Memory.allocUtf8String(text));
}
function safeString(object) {
  if (!object || object.isNull()) return null;
  try {
    const utf8 = sendObject(object, utf8Selector);
    return utf8.isNull() ? null : utf8.readUtf8String();
  } catch (_) { return null; }
}
function stringProperty(object, sel) {
  return safeString(sendObject(object, sel));
}
function osFields(query) {
  const found = {};
  for (const component of (query || "").split("&")) {
    const equal = component.indexOf("=");
    if (equal < 0) continue;
    let name;
    let value;
    try {
      name = decodeURIComponent(component.slice(0, equal).replace(/\+/g, " "));
      value = decodeURIComponent(component.slice(equal + 1).replace(/\+/g, " "));
    } catch (_) { continue; }
    if (/^(osVersion|mtOsVersion)$/i.test(name) && /^\d{1,3}(?:\.\d{1,3}){1,2}$/.test(value)) found[name] = value;
  }
  return found;
}
function inflateGzip(bytes, length) {
  if (Process.pointerSize !== 8) return null;
  const lib = Process.getModuleByName("libz.1.dylib");
  const version = new NativeFunction(lib.getExportByName("zlibVersion"), "pointer", []);
  const init = new NativeFunction(lib.getExportByName("inflateInit2_"), "int", ["pointer", "int", "pointer", "int"]);
  const inflate = new NativeFunction(lib.getExportByName("inflate"), "int", ["pointer", "int"]);
  const end = new NativeFunction(lib.getExportByName("inflateEnd"), "int", ["pointer"]);
  // Darwin arm64 z_stream: pointers and unsigned longs are 8 bytes; uInt is 4.
  const stream = Memory.alloc(112);
  stream.writeByteArray(new Uint8Array(112));
  const capacity = 1024 * 1024;
  const output = Memory.alloc(capacity);
  stream.writePointer(bytes);
  stream.add(8).writeU32(length);
  stream.add(24).writePointer(output);
  stream.add(32).writeU32(capacity);
  if (init(stream, 31, version(), 112) !== 0) return null;
  try {
    if (inflate(stream, 4) !== 1) return null;
    const size = capacity - stream.add(32).readU32();
    return output.readUtf8String(size);
  } finally { end(stream); }
}
function safeBodyMetadata(request) {
  const data = sendObject(request, bodySelector);
  if (data.isNull()) {
    return {representation: sendObject(request, bodyStreamSelector).isNull() ? "none" : "stream", os_fields: {}};
  }
  const length = Number(sendCount(data, lengthSelector));
  const result = {representation: "data", length, format: "unknown", os_fields: {}};
  if (!length || length > 1024 * 1024) return result;
  const bytes = sendObject(data, bytesSelector);
  if (bytes.isNull()) return result;
  const gzip = length >= 2 && bytes.readU8() === 0x1f && bytes.add(1).readU8() === 0x8b;
  if (!gzip && length >= 8 && bytes.readByteArray(8) && bytes.readU8() === 0x62 && bytes.add(1).readU8() === 0x70 && bytes.add(2).readU8() === 0x6c && bytes.add(3).readU8() === 0x69 && bytes.add(4).readU8() === 0x73 && bytes.add(5).readU8() === 0x74 && bytes.add(6).readU8() === 0x30 && bytes.add(7).readU8() === 0x30) { result.format = "binary-plist"; return result; }
  let content;
  try { content = gzip ? inflateGzip(bytes, length) : bytes.readUtf8String(length); } catch (_) { result.format = gzip ? "gzip-unreadable" : "binary"; return result; }
  if (content === null) { result.format = gzip ? "gzip-unreadable" : "binary"; return result; }
  if (gzip) result.compression = "gzip";
  const versionKey = /^(osVersion|mtOsVersion|systemVersion|productVersion|deviceOSVersion|softwareVersion|operatingSystemVersion)$/i;
  function recordVersion(key, value) {
    if (versionKey.test(key) && typeof value === "string" && /^\d{1,3}(?:\.\d{1,3}){1,2}$/.test(value)) {
      (result.os_fields[key] ||= []).push(value);
    }
  }
  function visit(value) {
    if (!value || typeof value !== "object") return;
    for (const [key, item] of Object.entries(value)) {
      recordVersion(key, item);
      if (item && typeof item === "object") visit(item);
    }
  }
  try { visit(JSON.parse(content)); result.format = "json"; return result; } catch (_) {}
  if (/^\s*<\?xml/.test(content) || /^\s*<plist\b/.test(content)) {
    result.format = "xml-plist";
    const pattern = /<key>\s*(osVersion|mtOsVersion|systemVersion|productVersion|deviceOSVersion|softwareVersion|operatingSystemVersion)\s*<\/key>\s*<string>\s*(\d{1,3}(?:\.\d{1,3}){1,2})\s*<\/string>/gi;
    for (const match of content.matchAll(pattern)) recordVersion(match[1], match[2]);
  } else if (/^(?:[^=&]+=[^&]*)(?:&|$)/.test(content)) {
    result.format = "form";
    for (const [key, value] of Object.entries(osFields(content))) result.os_fields[key] = [value];
  }
  return result;
}
function safeReportedPath(path) {
  // Asset paths may contain unique signed package identifiers. Preserve only
  // the asset endpoint and file type in diagnostic output.
  if (path === "/itunes-assets" || path.startsWith("/itunes-assets/")) {
    const extension = path.match(/\.(ipa|pkg|dmg)(?:$|\?)/i);
    return "/itunes-assets/<redacted>" + (extension ? extension[0].replace(/\?$/, "") : "");
  }
  const known = ["/bag.xml", "/WebObjects/MZBuy.woa/wa/buyProduct", "/WebObjects/MZSoftwareUpdate.woa/wa/viewSoftwareUpdates", "/report/2/xp_amp_appstore"];
  if (known.includes(path)) return path;
  // Report only a coarse route class; do not emit storefronts, IDs or opaque path segments.
  if (/\/catalog\//i.test(path)) return "/<catalog-route>";
  if (/\/search(?:\/|$)/i.test(path)) return "/<search-route>";
  if (/\/updates?(?:\/|$)/i.test(path)) return "/<updates-route>";
  return "/<redacted>";
}
function captureURL(urlObject, source, requestObject) {
  if (!urlObject || urlObject.isNull()) return;
  const host = stringProperty(urlObject, hostSelector);
  if (!host || !(host === "apple.com" || host.endsWith(".apple.com"))) return;
  const path = safeReportedPath(stringProperty(urlObject, pathSelector) || "/");
  const fields = osFields(stringProperty(urlObject, querySelector));
  const headers = {};
  let userAgentOS = null;
  const headerNames = [];
  if (requestObject && !requestObject.isNull()) {
    const dict = sendObject(requestObject, allHeadersSelector);
    if (!dict.isNull()) {
      const keys = sendObject(dict, allKeysSelector);
      if (!keys.isNull()) {
        const count = Math.min(Number(sendCount(keys, countSelector)), 256);
        for (let i = 0; i < count; i++) {
          const name = safeString(sendIndex(keys, objectAtIndexSelector, i));
          if (name && /^[A-Za-z0-9!#$%&'*+.^_`|~-]{1,128}$/.test(name)) headerNames.push(name);
        }
      }
    }
    for (const name of ["osVersion", "mtOsVersion"]) {
      const value = safeString(sendObject2(requestObject, headerValueSelector, makeString(name)));
      if (value && /^\d{1,3}(?:\.\d{1,3}){1,2}$/.test(value)) headers[name] = value;
    }
    const userAgent = safeString(sendObject2(requestObject, headerValueSelector, makeString("User-Agent")));
    const match = userAgent ? userAgent.match(/\biOS\/([0-9]+(?:\.[0-9]+)*)/i) : null;
    if (match) userAgentOS = match[1];
  }
  let body = null;
  if (requestObject && !requestObject.isNull() && host === "su.itunes.apple.com" && path === "/WebObjects/MZSoftwareUpdate.woa/wa/viewSoftwareUpdates") {
    try {
      body = safeBodyMetadata(requestObject);
      const encoding = safeString(sendObject2(requestObject, headerValueSelector, makeString("Content-Encoding")));
      if (encoding && /^(gzip|deflate|identity|br)$/i.test(encoding)) body.content_encoding = encoding.toLowerCase();
    } catch (_) { body = {representation: "unreadable"}; }
  }
  send({kind: source, host, path, request_id: requestObject && !requestObject.isNull() ? requestObject.toString() : null, os_fields: fields, os_headers: headers, header_names: headerNames, user_agent_ios: userAgentOS, body});
  return {host, path};
}
function hookInstance(className, methodName, callback) {
  const klass = getClass(Memory.allocUtf8String(className));
  if (klass.isNull()) return false;
  const method = getMethod(klass, selector(methodName));
  if (method.isNull()) return false;
  Interceptor.attach(getImplementation(method), callback);
  return true;
}
const requestClass = getClass(Memory.allocUtf8String("NSMutableURLRequest"));
if (requestClass.isNull()) throw new Error("NSMutableURLRequest unavailable");
const setURL = getMethod(requestClass, selector("setURL:"));
const setHeader = getMethod(requestClass, selector("setValue:forHTTPHeaderField:"));
if (setURL.isNull() || setHeader.isNull()) throw new Error("request selectors unavailable");
Interceptor.attach(getImplementation(setURL), {
  onEnter(args) {
    if (args[2].isNull()) return;
    try {
      const url = args[2];
      const host = stringProperty(url, hostSelector);
      if (!host || !(host === "apple.com" || host.endsWith(".apple.com"))) {
        return;
      }
      const path = safeReportedPath(stringProperty(url, pathSelector) || "/");
      const fields = osFields(stringProperty(url, querySelector));
      send({kind: "apple-url", host, path, os_fields: fields});
    } catch (_) {}
  }
});
Interceptor.attach(getImplementation(setHeader), {
  onEnter(args) {
    const url = sendObject(args[0], urlSelector);
    if (url.isNull()) return;
    const host = stringProperty(url, hostSelector);
    if (!host || !(host === "apple.com" || host.endsWith(".apple.com"))) return;
    const requestEndpoint = {host, path: safeReportedPath(stringProperty(url, pathSelector) || "/")};
    const name = safeString(args[3]);
    if (!name) return;
    if (/^(osVersion|mtOsVersion)$/i.test(name)) {
      const value = safeString(args[2]);
      if (value && /^\d{1,3}(?:\.\d{1,3}){1,2}$/.test(value)) send({kind: "apple-header", ...requestEndpoint, request_id: args[0].toString(), field: name, value});
    } else if (name.toLowerCase() === "user-agent") {
      const value = safeString(args[2]);
      if (!value) return;
      const match = value.match(/\biOS\/([0-9]+(?:\.[0-9]+)*)/i);
      if (match) send({kind: "apple-user-agent-os", ...requestEndpoint, request_id: args[0].toString(), ios_version: match[1]});
    }
  }
});
const taskHooks = [];
for (const name of [
  "dataTaskWithRequest:completionHandler:", "dataTaskWithRequest:",
  "uploadTaskWithRequest:fromData:completionHandler:", "uploadTaskWithRequest:fromData:",
  "downloadTaskWithRequest:completionHandler:", "downloadTaskWithRequest:"
]) {
  if (hookInstance("NSURLSession", name, {onEnter(args) {
    const request = args[2];
    const url = request.isNull() ? request : sendObject(request, urlSelector);
    const record = captureURL(url, "session-task-request", request);
    if (record) this.request = record;
  }})) taskHooks.push(name);
}
if (hookInstance("NSURLSessionTask", "resume", {onEnter(args) {
  const task = args[0];
  let request = sendObject(task, originalRequestSelector);
  if (request.isNull()) request = sendObject(task, currentRequestSelector);
  const url = request.isNull() ? request : sendObject(request, urlSelector);
  captureURL(url, "session-task-resume", request);
}})) taskHooks.push("NSURLSessionTask.resume");
// Match the task itself, never a global last request. Keep response bytes only
// inside the target process; emit only bounded format/presence metadata.
const updateResponses = new Map();
function isUpdateTask(task) {
  if (task.isNull()) return false;
  const request = sendObject(task, currentRequestSelector);
  if (request.isNull()) return false;
  const url = sendObject(request, urlSelector);
  if (url.isNull()) return false;
  return stringProperty(url, hostSelector) === "su.itunes.apple.com" &&
    stringProperty(url, pathSelector) === "/WebObjects/MZSoftwareUpdate.woa/wa/viewSoftwareUpdates";
}
if (hookInstance("AMSURLSession", "URLSession:dataTask:didReceiveData:", {onEnter(args) {
  try {
    const task = args[3], data = args[4], key = task.toString();
    if (!isUpdateTask(task) || data.isNull()) return;
    const length = Number(sendCount(data, lengthSelector));
    const entry = updateResponses.get(key) || {chunks: [], length: 0, truncated: false};
    if (length && entry.length + length <= 1024 * 1024) {
      entry.chunks.push(sendObject(data, bytesSelector).readByteArray(length));
      entry.length += length;
    } else if (length) entry.truncated = true;
    updateResponses.set(key, entry);
  } catch (_) {}
}})) taskHooks.push("AMSURLSession.didReceiveData");
if (hookInstance("AMSURLSession", "URLSession:task:didCompleteWithError:", {onEnter(args) {
  try {
    const task = args[3], key = task.toString();
    if (!isUpdateTask(task)) return;
    const entry = updateResponses.get(key);
    updateResponses.delete(key);
    const result = {kind: "updates-response", task_id: key, transport_error: !args[4].isNull(), chunks_observed: !!entry};
    if (entry) {
      result.length = entry.length;
      result.truncated = entry.truncated;
      if (!entry.truncated && entry.length) {
        const merged = Memory.alloc(entry.length);
        let offset = 0;
        for (const chunk of entry.chunks) { merged.add(offset).writeByteArray(chunk); offset += chunk.byteLength; }
        const gzip = entry.length >= 2 && merged.readU8() === 0x1f && merged.add(1).readU8() === 0x8b;
        let content = null;
        try { content = gzip ? inflateGzip(merged, entry.length) : merged.readUtf8String(entry.length); } catch (_) {}
        result.format = content === null ? "binary-or-unreadable" : /^\s*</.test(content) ? "xml" : /^[\s]*[\[{]/.test(content) ? "json" : "text-or-other";
        if (content !== null) result.contains_gemini_bundle_literal = content.includes("com.google.gemini");
        if (result.format === "json") {
          try {
            const parsed = JSON.parse(content), stats = {objects: 0, arrays: [], recognized_keys: [], gemini_records: []};
            const allowed = /^(updates|availableUpdates|softwareUpdates|updateItems|items|results|data|error|status|offers|applications|apps|purchases|assets|resources)$/i;
            function geminiVersions(node, output, depth) {
              if (!node || typeof node !== "object" || depth > 12) return;
              for (const [name, value] of Object.entries(node)) {
                if (/^(version|versionString|shortVersionString|softwareVersion|minimumOSVersion)$/i.test(name) &&
                    typeof value === "string" && /^\d{1,5}(?:\.\d{1,12}){1,4}$/.test(value)) output[name] = value;
                else if (value && typeof value === "object") geminiVersions(value, output, depth + 1);
              }
            }
            function visit(node, depth, parentKey) {
              if (!node || typeof node !== "object" || depth > 16) return;
              if (Array.isArray(node)) {
                stats.arrays.push({key: parentKey && allowed.test(parentKey) ? parentKey : "<other>", length: node.length});
                for (const child of node.slice(0, 1000)) visit(child, depth + 1, null);
              } else {
                stats.objects++;
                if (Object.values(node).some(value => value === "com.google.gemini")) {
                  const versions = {}; geminiVersions(node, versions, 0); stats.gemini_records.push(versions);
                }
                for (const [name, child] of Object.entries(node)) {
                  if (allowed.test(name) && !stats.recognized_keys.includes(name)) stats.recognized_keys.push(name);
                  visit(child, depth + 1, name);
                }
              }
            }
            visit(parsed, 0, null); result.structure = stats;
          } catch (_) { result.format = "json-invalid"; }
        }
      }
    }
    send(result);
  } catch (_) {}
}})) taskHooks.push("AMSURLSession.didComplete");
send({kind: "ready", request_hooks: ["NSMutableURLRequest.setURL:", "setValue:forHTTPHeaderField:"], task_hooks: taskHooks});
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--remote", default="127.0.0.1:27045")
    parser.add_argument("--process", default="appstored")
    parser.add_argument("--duration", type=int, default=180)
    args = parser.parse_args()
    device = frida.get_device_manager().add_remote_device(args.remote)
    matches = [process for process in device.enumerate_processes() if process.name == args.process]
    if len(matches) != 1:
        raise SystemExit(f"expected one {args.process!r} process; found {len(matches)}")
    session = device.attach(matches[0].pid)
    script = session.create_script(JS)
    script.on("message", lambda message, data: print(json.dumps({"process": args.process, "timestamp": time.time(), "event": message.get("payload", message)}, ensure_ascii=False), flush=True))
    script.load()
    try:
        time.sleep(args.duration)
    finally:
        script.unload()
        session.detach()


if __name__ == "__main__":
    main()
