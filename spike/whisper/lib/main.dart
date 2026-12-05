// Essai jetable de FAM-09 (#19) : Whisper sur l'appareil. Ne sera pas fusionné.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

void main() => runApp(const MaterialApp(home: SpikePage()));

class SpikeModel {
  const SpikeModel(this.label, this.file);
  final String label;
  final String file;

  // Uniquement le dépôt officiel de whisper.cpp sur Hugging Face.
  String get url =>
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$file';
}

const models = [
  SpikeModel('base (148 Mo)', 'ggml-base.bin'),
  SpikeModel('base quantifié q5_1 (60 Mo)', 'ggml-base-q5_1.bin'),
  SpikeModel('tiny (78 Mo)', 'ggml-tiny.bin'),
  SpikeModel('tiny quantifié q5_1 (32 Mo)', 'ggml-tiny-q5_1.bin'),
];

const maxRecording = Duration(seconds: 30);

class SpikePage extends StatefulWidget {
  const SpikePage({super.key});
  @override
  State<SpikePage> createState() => _SpikePageState();
}

class _SpikePageState extends State<SpikePage> {
  final _recorder = AudioRecorder();
  SpikeModel _model = models[1];
  String _status = 'Choisis un modèle puis télécharge-le.';
  double? _progress;
  bool _busy = false;
  bool _recording = false;
  Timer? _stopTimer;
  String? _audioPath;
  Duration? _audioDuration;
  Duration? _downloadTime;
  Duration? _transcribeTime;
  int? _modelBytes;
  String _text = '';

  Future<File> _modelFile(SpikeModel m) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/${m.file}');
  }

  Future<void> _refreshSize() async {
    final f = await _modelFile(_model);
    final size = await f.exists() ? await f.length() : null;
    setState(() => _modelBytes = size);
  }

  @override
  void initState() {
    super.initState();
    _refreshSize();
  }

  Future<void> _download() async {
    setState(() {
      _busy = true;
      _progress = 0;
      _status = 'Téléchargement de ${_model.file}...';
    });
    final target = await _modelFile(_model);
    final tmp = File('${target.path}.part');
    final client = http.Client();
    final watch = Stopwatch()..start();
    try {
      final res = await client.send(http.Request('GET', Uri.parse(_model.url)));
      if (res.statusCode != 200) throw 'code HTTP ${res.statusCode}';
      final total = res.contentLength ?? 0;
      var got = 0;
      final sink = tmp.openWrite();
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) setState(() => _progress = got / total);
      }
      await sink.close();
      await tmp.rename(target.path);
      _downloadTime = watch.elapsed;
      _status = 'Modèle prêt.';
    } catch (e) {
      _status = 'Le téléchargement a échoué : $e';
      if (await tmp.exists()) await tmp.delete();
    } finally {
      client.close();
      _progress = null;
      _busy = false;
      await _refreshSize();
    }
  }

  Future<void> _toggleRecord() async {
    if (_recording) return _stopRecord();
    if (!await _recorder.hasPermission()) {
      setState(() => _status = 'Autorise le micro pour enregistrer.');
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/message.wav';
    // WAV 16 kHz mono : le format attendu par whisper.cpp, sans conversion.
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
    _stopTimer = Timer(maxRecording, _stopRecord);
    setState(() {
      _recording = true;
      _status = 'Enregistrement en cours (30 s au plus)...';
    });
  }

  Future<void> _stopRecord() async {
    if (!_recording) return;
    _stopTimer?.cancel();
    _audioPath = await _recorder.stop();
    final f = File(_audioPath!);
    // En-tête WAV de 44 octets, puis 16 000 échantillons de 2 octets par seconde.
    final bytes = await f.length();
    setState(() {
      _recording = false;
      _audioDuration = Duration(milliseconds: ((bytes - 44) / 32).round());
      _status = 'Enregistrement terminé. Tu peux transcrire.';
    });
  }

  Future<void> _transcribe() async {
    final modelFile = await _modelFile(_model);
    if (!await modelFile.exists()) {
      setState(() => _status = 'Télécharge d\'abord le modèle.');
      return;
    }
    if (_audioPath == null) {
      setState(() => _status = 'Enregistre d\'abord un message.');
      return;
    }
    setState(() {
      _busy = true;
      _status = 'Transcription en cours...';
      _text = '';
    });
    final watch = Stopwatch()..start();
    try {
      // Le modèle de l'énumération ne sert qu'au nom : on passe le chemin du
      // fichier téléchargé, ce qui permet les versions quantifiées.
      final res = await const Whisper(model: WhisperModel.base).transcribe(
        transcribeRequest: TranscribeRequest(
          audio: _audioPath!,
          language: 'fr',
          isNoTimestamps: true,
          threads: Platform.numberOfProcessors.clamp(1, 8),
        ),
        modelPath: modelFile.path,
      );
      _transcribeTime = watch.elapsed;
      _text = res.text.trim();
      _status = 'Transcription terminée.';
    } catch (e) {
      _status = 'La transcription a échoué : $e';
    } finally {
      setState(() => _busy = false);
    }
  }

  String _results() {
    String mo(int? b) =>
        b == null ? 'non téléchargé' : '${(b / 1048576).toStringAsFixed(1)} Mo';
    String s(Duration? d) =>
        d == null ? '-' : '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';
    return [
      'Essai Whisper FAM-09',
      'Modèle : ${_model.file}',
      'Taille sur disque : ${mo(_modelBytes)}',
      'Temps de téléchargement : ${s(_downloadTime)}',
      'Durée audio : ${s(_audioDuration)}',
      'Temps de transcription : ${s(_transcribeTime)}',
      'Coeurs : ${Platform.numberOfProcessors}',
      'Texte : $_text',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Essai Whisper')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButton<SpikeModel>(
            isExpanded: true,
            value: _model,
            items: [
              for (final m in models)
                DropdownMenuItem(value: m, child: Text(m.label)),
            ],
            onChanged: _busy || _recording
                ? null
                : (m) {
                    setState(() {
                      _model = m!;
                      _transcribeTime = null;
                      _downloadTime = null;
                    });
                    _refreshSize();
                  },
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy || _recording ? null : _download,
            child: const Text('Télécharger'),
          ),
          if (_progress != null) LinearProgressIndicator(value: _progress),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _toggleRecord,
            child: Text(_recording ? 'Arrêter' : 'Enregistrer'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy || _recording ? null : _transcribe,
            child: const Text('Transcrire'),
          ),
          const SizedBox(height: 16),
          Text(_status, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SelectableText(_results()),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _results()));
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Résultats copiés.')),
                );
              }
            },
            child: const Text('Copier les résultats'),
          ),
        ],
      ),
    );
  }
}
