import 'dart:async';
import 'dart:convert';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/services/session_http.dart' as http;
import 'package:finanzas_verdes/services/session_manager.dart';
import 'package:flutter/material.dart';
import 'draft_commit.dart';
import 'draft_storage_native.dart' if (dart.library.js_interop) 'draft_storage_web.dart';

const draftPrefix = 'FV_BORRADOR_V1:';
const draftLifetime = Duration(hours:24);
const _cryptoTimeout = Duration(seconds: 5);

// Stable comparison of server snapshots; map ordering is not data modification.
Object? _canonical(Object? value) {
  if (value is Map) {
    final keys=value.keys.map((k)=>k.toString()).toList()..sort();
    return {for(final k in keys) k:_canonical(value[k])};
  }
  if (value is List) return value.map(_canonical).toList();
  return value;
}
String draftFingerprint(Object? value) => jsonEncode(_canonical(value));

String draftSlot(String api, SessionIdentity identity, int company, String form) =>
  '$draftPrefix${base64Url.encode(utf8.encode(jsonEncode([api,identity.userId,identity.roleId,identity.version,company,form])))}';

/// Stores only explicit field snapshots, never passwords, tokens, attachments or
/// entire widget trees. Reopening always requires normal server authorization.
class LocalFormDraft {
  final int company;
  final String form;
  final Object? baseline;
  final Map<String,dynamic> Function() capture;
  final void Function(Map<String,dynamic>) restore;
  final bool Function() canCapture;
  LocalFormDraft({required this.company,required this.form,required this.baseline,
    required this.capture,required this.restore,required this.canCapture});

  final status=ValueNotifier<String>('Preparando protección del borrador…');
  Timer? _timer;
  DraftCipher? _cipher;
  String? _slot, _envelope, _last;
  String? _initial;
  int _generation=-1;
  bool _closed=false, _ready=false, _inProgress=false, _finished=false;
  Future<void>? _writing;
  bool get _same => fvSession.active && fvSession.generation==_generation;
  bool _ownsEnvelope = false;
  int? _serverEpoch;
  final _elapsed = Stopwatch();
  int get _serverNow => _serverEpoch! + _elapsed.elapsedMilliseconds;
  int get _cutoff => _serverNow - draftLifetime.inMilliseconds;
  bool get _canCommit => !_closed && !_finished && _ready && _same;
  void _pauseConflict() {
    _ready=false;
    _timer?.cancel();
    _status('Otro formulario modificó este borrador. No se sobrescribió.');
  }
  void _reportCommit(DraftCommit result) {
    if (result == DraftCommit.conflict) {
      _pauseConflict();
    } else if (result == DraftCommit.busy) {
      _status('Otro formulario está protegiendo el borrador. Se reintentará.');
    }
  }
  void _status(String s) { if (!_closed) status.value=s; }

  Future<void> open(BuildContext context) async {
    if (_closed || _finished || _slot!=null) return;
    final identity=fvSession.identity;
    final token=fvSession.token;
    if (company<=0 || identity==null || token==null || !DraftCipher.supported) {
      _status('Borrador persistente no disponible. Conserva abierta esta pantalla.'); return;
    }
    _generation=fvSession.generation;
    try {
      _initial=draftFingerprint(capture());
      _slot=draftSlot(Global.baseUrl,identity,company,form);
      final r=await http.get(Uri.parse('${Global.baseUrl}client/mipyme/$company/draft-key'),
        headers:{'Authorization':'Bearer $token'},timeout:const Duration(seconds:15));
      if (_closed || _finished || !_same || !context.mounted) return;
      if (r.statusCode!=200) throw StateError('Protección no autorizada');
      final body=jsonDecode(r.body) as Map;
      final serverEpoch = body['servidor_ms'];
      if (serverEpoch is! int || serverEpoch <= 0 || serverEpoch > 8640000000000000) {
        throw StateError('Hora de protección no válida');
      }
      _serverEpoch = serverEpoch;
      _elapsed.start();
      _cipher=await DraftCipher.create(body['clave'] as String).timeout(_cryptoTimeout);
      if (_closed || _finished || !_same || !context.mounted) return;
      _envelope=DraftCipher.read(_slot!);
      if (_envelope!=null) {
        Map<String,dynamic>? saved;
        var expired = false;
        try {
          final clear=await _cipher!.decrypt(_envelope!,_slot!,_cutoff,_serverNow).timeout(_cryptoTimeout);
          saved=Map<String,dynamic>.from(jsonDecode(clear) as Map);
        } on DraftExpired {
          expired = true;
        } catch (_) { /* Never overwrite an unreadable draft silently. */ }
        if (_closed || _finished || !_same || !context.mounted) return;
        if (expired) {
          final result = await DraftCipher.commit(_slot!, _envelope, null,
              canCommit: () => !_closed && !_finished && _same && context.mounted);
          if (_closed || _finished || !_same || !context.mounted) return;
          if (result != DraftCommit.applied) {
            _status('No se pudo retirar el borrador vencido. Abre nuevamente el formulario.');
            return;
          }
          _envelope = null;
        } else {
          final sameBaseline=saved!=null && saved['baseline']==draftFingerprint(baseline) && saved['data'] is Map;
          final choice=await showDialog<String>(context:context,barrierDismissible:false,builder:(ctx)=>AlertDialog(
            title:Text(sameBaseline?'Borrador local disponible':'Borrador local no compatible'),
            content:Text(sameBaseline
              ?'Hay datos pendientes de este formulario. Puedes recuperarlos, revisarlos y guardarlos. No han sido registrados en la base de datos. Recuperarlos sustituye los campos actuales.'
              :'El registro del servidor cambió o no se pudo abrir el borrador. No se aplicará ni sobrescribirá sin tu decisión.'),
            actions:[
              TextButton(onPressed:()=>Navigator.pop(ctx,'keep'),child:const Text('Conservar sin aplicar')),
              TextButton(onPressed:()=>Navigator.pop(ctx,'discard'),child:const Text('Descartar borrador')),
              if(sameBaseline) FilledButton(onPressed:()=>Navigator.pop(ctx,'restore'),child:const Text('Recuperar datos')),
            ]));
          if (_closed || _finished || !_same || !context.mounted) return;
          // Compare the envelope before deleting/restoring to detect another tab.
          if (DraftCipher.read(_slot!)!=_envelope) throw StateError('Borrador cambiado en otra pestaña');
          if (choice=='restore' && sameBaseline) {
            final data=Map<String,dynamic>.from(saved!['data'] as Map);
            restore(data);
            _ownsEnvelope = true;
            _last=draftFingerprint(data);
            _status('Borrador recuperado. Revisa y guarda los cambios.');
          } else if(choice=='discard') {
            final result = await DraftCipher.commit(_slot!, _envelope, null,
                canCommit: () => !_closed && !_finished && _same && context.mounted);
            if (_closed || _finished || !_same || !context.mounted) return;
            if (result != DraftCommit.applied) {
              _status('El borrador cambió o está ocupado. No se descartó.');
              return;
            }
            _envelope=null;
          } else {
            _status('Borrador anterior conservado. Protección automática pausada para este formulario.'); return;
          }
        }
      }
      _ready=true;
      if (_last==null) _status('Protección local activa (24 horas).');
      _timer=Timer.periodic(const Duration(milliseconds:500),(_)=>unawaited(flush()));
      await flush();
    } catch (_) { _status('No fue posible proteger el borrador. Conserva abierta esta pantalla.'); }
  }

  Future<void> flush() async {
    if (_closed || _finished || !_ready || !_same || !canCapture()) return;
    if (_inProgress) {
      await _writing;
      if (_inProgress || !_canCommit || !canCapture()) return;
    }
    String text;
    try { text=draftFingerprint(capture()); } catch (_) { _status('No se pudo leer el formulario para el borrador.'); return; }
    if(text==_last || (text==_initial && _envelope==null)) return;
    if(text.length>maxDraftChars) { _status('Borrador demasiado extenso para protección local.');return; }
    _inProgress=true;
    _writing=_write(text);
    try { await _writing; } finally { _inProgress=false; _writing=null; }
  }

  Future<void> _write(String text) async {
    try {
      if (!_canCommit) return;
      if (text == _initial) {
        final result = await DraftCipher.commit(_slot!, _envelope, null,
            canCommit: () => _canCommit);
        if (result == DraftCommit.applied) {
          _envelope=null; _last=text; _status('Sin cambios pendientes.');
        } else { _reportCommit(result); }
        return;
      }
      final at = _serverNow;
      final encoded = await _cipher!.encrypt(jsonEncode({
        'baseline': draftFingerprint(baseline), 'data': jsonDecode(text)
      }), _slot!, at).timeout(_cryptoTimeout);
      if (!_canCommit) return;
      final result = await DraftCipher.commit(_slot!, _envelope, encoded,
          canCommit: () => _canCommit);
      if (result == DraftCommit.applied) {
        _envelope=encoded; _ownsEnvelope=true; _last=text;
        _status('Borrador local protegido. Falta guardar en el servidor.');
      } else { _reportCommit(result); }
    } catch (_) { _status('No se pudo actualizar el borrador local. Conserva abierta esta pantalla.'); }
  }

  /// Call only after the mutation returns its actual success response. This
  /// stops queued writes before removing the encrypted data for this slot.
  Future<void> saved() async {
    _finished=true;
    _ready=false;_timer?.cancel();
    await _writing;
    try {
      if (!_closed && _same && _slot!=null && _envelope!=null && !_ownsEnvelope) {
        _status('Guardado confirmado; se conservó el borrador anterior.');
        return;
      }
      if (!_closed && _same && _slot!=null && _envelope!=null && _ownsEnvelope) {
        final result = await DraftCipher.commit(_slot!, _envelope, null,
            canCommit: () => !_closed && _same);
        if (result == DraftCommit.applied) {
          _envelope=null;
        } else {
          _status('Guardado confirmado; se conservó el borrador de otro formulario o no se pudo limpiar.');
          return;
        }
      }
      _status('Cambios guardados en el servidor.');
    } catch (_) { _status('Guardado confirmado; el borrador local no se pudo limpiar.'); }
  }

  void close() {
    _closed=true;_ready=false;_timer?.cancel();_elapsed.stop();_cipher=null;status.dispose();
  }
}

class DraftStatus extends StatelessWidget {
  final LocalFormDraft? draft;
  const DraftStatus(this.draft,{super.key});
  @override
  Widget build(BuildContext context) {
    final current=draft;
    if(current==null)return const SizedBox.shrink();
    return ValueListenableBuilder<String>(valueListenable:current.status,builder:(context,value,_)=>
      Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Text(value,style:Theme.of(context).textTheme.bodySmall)));
  }
}
