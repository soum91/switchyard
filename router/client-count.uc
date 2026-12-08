// Runs outside rpcd. Only count hostapd-confirmed associated local stations.
'use strict';
import { popen, writefile, rename } from 'fs';

function read(cmd) {
	let p = popen(cmd, 'r');
	if (!p) return '';
	let out = p.read('all');
	p.close();
	return out || '';
}
let objects = split(read("ubus -t 1 list 'hostapd.*' 2>/dev/null"), '\n');
let clients = {};
let n = 0;
for (let obj in objects) {
	obj = trim(obj);
	if (!match(obj, /^hostapd[.][a-zA-Z0-9_.-]+$/)) continue;
	if (++n > 8) exit(1);
	let raw = read("ubus -t 1 call '" + obj + "' get_clients 2>/dev/null");
	let data;
	try { data = json(raw); } catch (e) { exit(1); }
	if (!data || type(data.clients) != 'object') exit(1);
	for (let mac in data.clients)
		if (match(lc(mac), /^([0-9a-f]{2}:){5}[0-9a-f]{2}$/) && data.clients[mac].assoc == true)
			clients[lc(mac)] = true;
}
// If hostapd isn't available, leave the count unknown.
if (!n) exit(1);
let path = '/tmp/switchyard-client-count.json';
writefile(path + '.tmp', sprintf('%J', { at: time(), count: length(keys(clients)) }));
rename(path + '.tmp', path);
