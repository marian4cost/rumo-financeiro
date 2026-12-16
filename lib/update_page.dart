import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_update.dart';

class UpdatePage extends StatefulWidget {
  const UpdatePage({super.key});

  @override
  State<UpdatePage> createState() => _UpdatePageState();
}

class _UpdatePageState extends State<UpdatePage> with WidgetsBindingObserver {
  final update = AppUpdate();
  String? installed;
  UpdateRelease? release;
  String? error;
  bool busy = true;
  bool ready = false;
  bool permission = false;
  bool requestedInstall = false;
  int? percent;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    update.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && ready) refreshPermission();
  }

  Future<void> refreshPermission() async {
    final allowed = await update.canInstall();
    if (mounted) setState(() => permission = allowed);
  }

  Future<void> perform(Future<void> Function() operation) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await operation();
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() => error = e.message ?? 'Falha ao abrir o instalador.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Não foi possível concluir. Confira a conexão e tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> check() => perform(() async {
    final running = await update.installedVersion();
    if (!mounted) return;
    setState(() {
      installed = running;
      release = null;
      ready = false;
      requestedInstall = false;
    });
    final latest = await update.check(running);
    if (mounted) setState(() => release = latest);
  });

  Future<void> download(UpdateRelease latest) => perform(() async {
    setState(() => percent = 0);
    try {
      await update.download(latest, (value) {
        final next = (value * 100).floor();
        if (mounted && percent != next) setState(() => percent = next);
      });
      if (!mounted) return;
      await refreshPermission();
      if (mounted) setState(() => ready = true);
    } finally {
      if (mounted) setState(() => percent = null);
    }
  });

  Future<void> install(UpdateRelease latest) => perform(() async {
    await refreshPermission();
    if (mounted && permission) {
      await update.install(latest);
      if (mounted) setState(() => requestedInstall = true);
    }
  });

  @override
  Widget build(BuildContext context) {
    final latest = release;
    final progress = percent;
    return Scaffold(
      appBar: AppBar(title: const Text('Atualizações')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('Rumo Financeiro'),
              subtitle: Text(
                installed == null
                    ? 'Consultando a versão instalada…'
                    : 'Versão instalada: $installed',
              ),
            ),
            const SizedBox(height: 16),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (busy)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(
                  value: progress == null ? null : progress / 100,
                ),
              ),
            if (progress != null) Text('Baixando atualização… $progress%'),
            if (latest == null && !busy && error == null)
              const Text('Você está usando a versão mais recente.'),
            if (latest != null) ...[
              Text(
                'Versão disponível: ${latest.version}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                '${(latest.bytes / 1000000).toStringAsFixed(1).replaceFirst('.', ',')} MB',
              ),
              const SizedBox(height: 12),
              const Text(
                'A atualização é instalada sobre o app atual e mantém os dados no aparelho.',
              ),
              if (ready && !permission) ...[
                const SizedBox(height: 12),
                const Text(
                  'O APK foi verificado. Autorize o Rumo Financeiro a instalar apps para continuar.',
                ),
                TextButton(
                  onPressed: busy ? null : () => perform(update.openPermission),
                  child: const Text('Abrir permissão do Android'),
                ),
              ],
              if (requestedInstall)
                const Text('Confirme a atualização no instalador do Android.'),
              if (!ready || permission)
                FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => ready ? install(latest) : download(latest),
                  icon: Icon(ready ? Icons.system_update_alt : Icons.download),
                  label: Text(
                    ready ? 'Instalar atualização' : 'Baixar atualização',
                  ),
                ),
            ],
            OutlinedButton(
              onPressed: busy ? null : check,
              child: const Text('Buscar atualizações'),
            ),
          ],
        ),
      ),
    );
  }
}
