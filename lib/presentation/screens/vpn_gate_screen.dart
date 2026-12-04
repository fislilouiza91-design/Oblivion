import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:openvpn_flutter/openvpn_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../providers/tunnel_providers.dart';
import '../widgets/flag_icon.dart';

class VpnGateServer {
  const VpnGateServer({
    required this.host, required this.ip, required this.country,
    required this.code, required this.score, required this.ping,
    required this.speed, required this.uptime, required this.config,
  });
  final String host, ip, country, code, config;
  final int score, ping, speed, uptime;

  static VpnGateServer? parse(List<String> r) {
    if (r.length < 15) return null;
    try {
      final host=r[0].trim(), ip=r[1].trim(), country=r[5].trim();
      final code=r[6].trim().toUpperCase(), encoded=r[14].trim();
      if(host.isEmpty || ip.isEmpty || country.isEmpty ||
          !RegExp(r'^[A-Z]{2}$').hasMatch(code) || encoded.isEmpty) return null;
      final config=utf8.decode(base64.decode(encoded));
      if(!_safeConfig(config)) return null;
      return VpnGateServer(
        host:host, ip:ip, country:country, code:code,
        score:int.tryParse(r[2])??0, ping:int.tryParse(r[3])??0,
        speed:int.tryParse(r[4])??0, uptime:int.tryParse(r[8])??0,
        config:config,
      );
    } catch (_) { return null; }
  }

  static bool _safeConfig(String config) {
    if(config.length>262144) return false;
    final lower=config.toLowerCase();
    if(!lower.contains('<ca>') || !lower.contains('</ca>') ||
        !lower.contains('auth-user-pass')) return false;
    final blocked=RegExp(
      r'^\s*(up|down|plugin|script-security|route-up|ipchange|tls-verify|'
      r'learn-address|management|config|cd|daemon|log|log-append|writepid|'
      r'client-connect|client-disconnect|auth-user-pass-verify|tmp-dir|'
      r'askpass|pkcs11-providers|setenv)\b', caseSensitive:false);
    var remote=false;
    for(final raw in config.split('\n')) {
      final line=raw.trim();
      if(line.isEmpty || line.startsWith('#') || line.startsWith(';')) continue;
      if(blocked.hasMatch(line)) return false;
      if(line.toLowerCase().startsWith('remote ')) {
        final p=line.split(RegExp(r'\s+'));
        if(p.length<3 || !RegExp(r'^[a-zA-Z0-9.-]+$').hasMatch(p[1]) ||
            p[1].startsWith('.') || p[1].endsWith('.')) return false;
        final port=int.tryParse(p[2]);
        if(port==null || port<1 || port>65535) return false;
        remote=true;
      }
    }
    return remote;
  }
}

class VpnGateScreen extends ConsumerStatefulWidget {
  const VpnGateScreen({super.key});
  @override
  ConsumerState<VpnGateScreen> createState()=>_VpnGateScreenState();
}

class _VpnGateScreenState extends ConsumerState<VpnGateScreen> {
  static final Uri _api=Uri.parse('https://www.vpngate.net/api/iphone/');
  late final OpenVPN _vpn;
  final _search=TextEditingController();
  List<VpnGateServer> _servers=[];
  VpnGateServer? _selected;
  VPNStage _stage=VPNStage.disconnected;
  VpnStatus? _traffic;
  bool _loading=true, _busy=false;
  String? _error, _exitIp;

  @override
  void initState() {
    super.initState();
    _vpn=OpenVPN(
      onVpnStageChanged:(stage, raw) {
        if(!mounted) return;
        setState(() { _stage=stage; if(stage.isDisconnected) _busy=false; });
        if(stage==VPNStage.connected) unawaited(_verifyIp());
      },
      onVpnStatusChanged:(status) { if(mounted) setState(()=>_traffic=status); },
    );
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      await _vpn.initialize(localizedDescription:'NexaVPN - VPN Gate',
        showTrafficInNotification:false);
      if(!mounted) return;
      setState(()=>_stage=_vpn.currentStage);
      await _load();
    } catch(e) {
      if(mounted) setState(() { _loading=false; _error='OpenVPN engine: $e'; });
    }
  }

  List<String> _csv(String line) {
    final out=<String>[], b=StringBuffer();
    var quoted=false;
    for(var i=0;i<line.length;i++) {
      final c=line[i];
      if(c=='"') {
        if(quoted && i+1<line.length && line[i+1]=='"') { b.write('"'); i++; }
        else { quoted=!quoted; }
      } else if(c==',' && !quoted) { out.add(b.toString()); b.clear(); }
      else { b.write(c); }
    }
    out.add(b.toString());
    return out;
  }

  Future<void> _load() async {
    setState(() { _loading=true; _error=null; });
    try {
      final res=await http.get(_api).timeout(const Duration(seconds:25));
      if(res.statusCode!=200) throw Exception('HTTP \${res.statusCode}');
      final lines=const LineSplitter().convert(utf8.decode(res.bodyBytes,allowMalformed:true));
      var header=false;
      final list=<VpnGateServer>[];
      for(final line in lines) {
        if(line.trim().isEmpty) continue;
        if(line.trim()=='*') break;
        if(!header) { if(line.startsWith('#HostName,')) header=true; continue; }
        if(line.startsWith('#')) continue;
        final s=VpnGateServer.parse(_csv(line));
        if(s!=null) list.add(s);
      }
      list.sort((a,b)=>b.score.compareTo(a.score));
      if(!mounted) return;
      setState(() { _servers=list; _selected=list.isEmpty?null:list.first; _loading=false;
        if(list.isEmpty) _error='No compatible OpenVPN servers found. Refresh the list.'; });
    } catch(e) {
      if(mounted) setState(() { _loading=false; _error='Could not load VPN Gate servers: $e'; });
    }
  }

  List<VpnGateServer> get _visible {
    final q=_search.text.trim().toLowerCase();
    if(q.isEmpty) return _servers;
    return _servers.where((s)=>s.country.toLowerCase().contains(q) ||
      s.code.toLowerCase().contains(q) || s.ip.contains(q) ||
      s.host.toLowerCase().contains(q)).toList();
  }

  Future<void> _connect(VpnGateServer s) async {
    if(_busy) return;
    if(_stage.isConnected) { await _disconnect(); return; }
    setState(() { _busy=true; _selected=s; _error=null; _exitIp=null; });
    try {
      final old=ref.read(tunnelProvider);
      if(old.stage.isActive || old.stage.isBusy) {
        await ref.read(tunnelProvider.notifier).disconnect();
      }
      final started=await _vpn.connect(s.config,'\${s.country} - \${s.ip}',
        username:'vpn',password:'vpn');
      if(!started && mounted) setState(()=>_busy=false);
    } on PlatformException catch(e) {
      if(mounted) setState(() { _busy=false; _error='\${e.code}: \${e.message ?? 'OpenVPN failed'}'; });
    } catch(e) {
      if(mounted) setState(() { _busy=false; _error='Connection error: $e'; });
    }
  }

  Future<void> _disconnect() async {
    setState(()=>_busy=true);
    await _vpn.disconnect();
    if(mounted) setState(() { _busy=false; _stage=_vpn.currentStage; _exitIp=null; });
  }

  Future<void> _verifyIp() async {
    try {
      final r=await http.get(Uri.parse('https://api.ipify.org?format=text'))
        .timeout(const Duration(seconds:12));
      if(r.statusCode==200 && mounted) setState(()=>_exitIp=r.body.trim());
    } catch (_) { if(mounted) setState(()=>_exitIp=null); }
  }

  String get _stageText {
    if(_stage.isConnected) return 'Connected';
    if(_stage.isConnecting || _busy) return 'Connecting…';
    return switch(_stage) {
      VPNStage.denied=>'Permission denied',
      VPNStage.auth_failed=>'Server rejected authentication',
      VPNStage.error=>'Connection failed',
      VPNStage.disconnected=>'Disconnected',
      _=>_stage.name.replaceAll('_',' '),
    };
  }

  String _speed(int bps)=>bps<=0?'—':'\${(bps/1000000).toStringAsFixed(1)} Mbps';
  String _uptime(int sec)=>sec<=0?'—':sec>=86400?'\${sec~/86400}d':'\${sec~/3600}h';

  @override
  void dispose() { _search.dispose(); _vpn.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final p=context.palette;
    final rows=_visible;
    return CupertinoPageScaffold(
      backgroundColor:p.canvas,
      navigationBar:CupertinoNavigationBar(
        middle:const Text('Free VPN servers'),
        trailing:CupertinoButton(padding:EdgeInsets.zero,
          onPressed:_loading?null:_load,
          child:const Icon(CupertinoIcons.refresh,size:20)),
      ),
      child:SafeArea(child:Column(children:[
        Padding(padding:const EdgeInsets.fromLTRB(16,12,16,8),
          child:CupertinoSearchTextField(controller:_search,
            placeholder:'Search country, IP or server',
            onChanged:(_)=>setState((){}))),
        if(_stage.isConnected)
          Container(width:double.infinity,margin:const EdgeInsets.symmetric(horizontal:16,vertical:6),
            padding:const EdgeInsets.all(12),
            decoration:BoxDecoration(color:p.primary.withValues(alpha:0.12),
              borderRadius:BorderRadius.circular(12)),
            child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Text('VPN Gate • Connected',style:AppText.rowTitle(p.primary)),
              Text('Exit IP: \${_exitIp??'Checking…'}',textDirection:TextDirection.ltr,
                style:AppText.caption(p.label)),
              if(_traffic?.speedIn!=null)
                Text('↓ \${_traffic!.speedIn} B/s  ↑ \${_traffic!.speedOut??'—'} B/s',
                  style:AppText.caption(p.labelSecondary)),
              Align(alignment:Alignment.centerRight,
                child:CupertinoButton(padding:const EdgeInsets.symmetric(horizontal:12,vertical:2),
                  onPressed:_busy?null:_disconnect,child:const Text('Disconnect'))),
            ]))
        else Padding(padding:const EdgeInsets.all(6),
          child:Text(_stageText,style:AppText.caption(p.labelSecondary))),
        if(_error!=null) Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:4),
          child:Text(_error!,textAlign:TextAlign.center,style:AppText.caption(p.danger))),
        Expanded(child:_loading?const Center(child:CupertinoActivityIndicator()):
          rows.isEmpty?Center(child:Text('No matching servers',style:AppText.state(p.labelSecondary))):
          ListView.builder(padding:const EdgeInsets.fromLTRB(12,4,12,16),
            itemCount:rows.length,itemBuilder:(context,i) {
              final s=rows[i], selected=identical(s,_selected);
              return Padding(padding:const EdgeInsets.only(bottom:8),
                child:CupertinoButton(padding:EdgeInsets.zero,
                  onPressed:_busy?null:()=>_connect(s),
                  child:Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:12),
                    decoration:BoxDecoration(color:selected?p.primary.withValues(alpha:0.10):p.card,
                      borderRadius:BorderRadius.circular(12),
                      border:Border.all(color:selected?p.primary:p.card,width:selected?1:0.5)),
                    child:Row(children:[
                      FlagIcon(countryCode:s.code),const SizedBox(width:10),
                      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                        Text(s.country,style:AppText.rowTitle(p.label)),
                        Text(s.ip,textDirection:TextDirection.ltr,style:AppText.caption(p.labelSecondary)),
                        Text('\${s.ping>0?s.ping.toString()+' ms':'Ping —'}  ·  \${_speed(s.speed)}  ·  \${_uptime(s.uptime)}',
                          style:AppText.caption(p.labelSecondary)),
                      ])),
                      if(_busy&&selected) const CupertinoActivityIndicator()
                      else Icon(_stage.isConnected&&selected?CupertinoIcons.stop_circle:CupertinoIcons.play_circle,
                        color:p.primary,size:22),
                    ]))));
            })),
        Padding(padding:const EdgeInsets.fromLTRB(18,4,18,10),
          child:Text('Volunteer-operated public servers. Availability changes; avoid banking or sensitive accounts on unknown relays.',
            textAlign:TextAlign.center,style:AppText.caption(p.labelSecondary))),
      ])),
    );
  }
}
