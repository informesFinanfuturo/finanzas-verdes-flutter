import 'package:flutter/material.dart';

/// Copia voluntaria del documento del cliente, sin modificar su identificacion.
class BotonDocumentoComoNit extends StatelessWidget {
  const BotonDocumentoComoNit({
    super.key,
    required this.documento,
    required this.tipoPersona,
    required this.nitController,
    this.habilitado = true,
  });

  final Object? documento;
  final String tipoPersona;
  final TextEditingController nitController;
  final bool habilitado;

  @override
  Widget build(BuildContext context) {
    if (tipoPersona != 'Natural') return const SizedBox.shrink();
    final valor = documento?.toString().trim() ?? '';
    // Misma validacion vigente de isDocumentoONit en la API.
    final valido = RegExp(r'^[0-9]{6,10}$').hasMatch(valor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          key: const ValueKey('usarDocumentoComoNit'),
          onPressed: habilitado && valido
              ? () {
                  nitController.value = TextEditingValue(
                    text: valor,
                    selection: TextSelection.collapsed(offset: valor.length),
                  );
                }
              : null,
          icon: const Icon(Icons.content_copy_rounded, size: 17),
          label: const Text('Usar documento como NIT'),
        ),
        if (!valido)
          Text(
            valor.isEmpty
                ? 'El cliente no tiene documento registrado.'
                : 'El documento debe tener entre 6 y 10 dígitos para usarlo como NIT.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
