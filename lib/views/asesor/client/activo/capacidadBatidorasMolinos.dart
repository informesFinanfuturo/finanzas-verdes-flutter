import 'package:finanzas_verdes/views/asesor/client/activo/campoTecnicoVerde.dart';
import 'package:flutter/material.dart';

/// Presenta una capacidad sin convertir entre volumen y masa.
/// Los controladores conservan las claves del contrato de inventario existente.
class CapacidadBatidorasMolinos extends StatelessWidget {
  static const litros = 'capacidad_actual_l';
  static const kilogramos = 'capacidad_actual_kg';
  static const desconocido = 'desconocido';

  final String? unidad;
  final TextEditingController controlLitros;
  final TextEditingController controlKg;
  final ValueChanged<String> onUnidadChanged;
  final ValueChanged<String> onCapacidadChanged;

  const CapacidadBatidorasMolinos({super.key, required this.unidad,
    required this.controlLitros, required this.controlKg,
    required this.onUnidadChanged, required this.onCapacidadChanged});

  static bool esCapacidad(String clave) => clave == litros || clave == kilogramos;

  static bool incluirAlGuardar(String clave, String? unidad, bool editada) =>
      !esCapacidad(clave) || !editada || clave == unidad;

  static String? unidadInicial(String l, String kg) {
    if (l.trim().isNotEmpty) return litros;
    if (kg.trim().isNotEmpty) return kilogramos;
    return null;
  }

  static bool admiteSugerencia(String clave, String? unidad, Map candidatos) {
    if (!esCapacidad(clave)) return true;
    if (unidad != null) return unidad == clave;
    // No seleccionar arbitrariamente si la IA propone ambas unidades.
    return !(candidatos.containsKey(litros) && candidatos.containsKey(kilogramos));
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final conocida = esCapacidad(unidad ?? '');
    final selector = InputDecorator(
      decoration: InputDecoration(
        labelText: 'Unidad de capacidad',
        filled: true,
        fillColor: tema.colorScheme.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      isEmpty: unidad == null,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          key: const ValueKey('batidoras-unidad-capacidad'),
          value: unidad,
          isExpanded: true,
          hint: const Text('Selecciona la unidad'),
          items: const [
            DropdownMenuItem(value: litros, child: Text('Litros (L)')),
            DropdownMenuItem(value: kilogramos, child: Text('Kilogramos (kg)')),
            DropdownMenuItem(value: desconocido, child: Text('No se conoce')),
          ],
          onChanged: (v) {
            if (v == null || v == unidad) return;
            onUnidadChanged(v);
          },
        ),
      ),
    );
    final capacidad = conocida
      ? CampoTecnicoVerde(
          key: ValueKey('batidoras-capacidad-$unidad'),
          campo: {'codigo': unidad!, 'etiqueta': 'Capacidad actual', 'tipo': 'numero'},
          controller: unidad == litros ? controlLitros : controlKg,
          onChanged: (_) => onCapacidadChanged(unidad!),
        )
      : TextFormField(
          key: const ValueKey('batidoras-capacidad-sin-unidad'),
          enabled: false,
          decoration: InputDecoration(
            labelText: 'Capacidad actual',
            filled: true,
            fillColor: tema.colorScheme.surface,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
    return LayoutBuilder(builder: (context, limites) {
      final ancho = limites.maxWidth;
      final mitad = ancho >= 620 ? (ancho - 16) / 2 : ancho;
      return Wrap(spacing: 16, runSpacing: 16, crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(width: mitad, child: capacidad),
          SizedBox(width: mitad, child: selector),
        ],
      );
    });
  }
}
