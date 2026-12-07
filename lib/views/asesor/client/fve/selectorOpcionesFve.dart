import 'package:flutter/material.dart';

/// Selector visual compartido de negociación. No altera los valores enviados.
class SelectorOpcionesFve extends StatelessWidget {
  final String? valor;
  final Map<String, String> opciones;
  final Map<String, String> descripciones;
  final ValueChanged<String?>? onChanged;
  final FormFieldValidator<String>? validator;
  final InputDecoration decoration;
  final ColorScheme? colores;

  const SelectorOpcionesFve({
    super.key,
    required this.valor,
    required this.opciones,
    required this.onChanged,
    this.descripciones = const {},
    this.validator,
    this.decoration = const InputDecoration(),
    this.colores,
  });

  @override
  Widget build(BuildContext context) {
    final paleta = colores ?? Theme.of(context).colorScheme;
    final seleccionado = opciones.containsKey(valor) ? valor : null;
    // Mantener el campo sincronizado si se recarga el valor o cambia el catálogo.
    final clave = ValueKey<String?>(seleccionado);
    if (opciones.length >= 4) {
      return DropdownButtonFormField<String>(
        key: clave,
        initialValue: seleccionado,
        isExpanded: true,
        decoration: decoration,
        items: [
          for (final opcion in opciones.entries)
            DropdownMenuItem<String>(value: opcion.key,
              child: Text(opcion.value, overflow: TextOverflow.ellipsis)),
        ],
        validator: validator,
        onChanged: onChanged,
      );
    }
    return FormField<String>(
      key: clave,
      initialValue: seleccionado,
      validator: validator,
      enabled: onChanged != null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (decoration.labelText != null) ...[
            Text(decoration.labelText!, style: TextStyle(color: paleta.onSurface,
              fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
          ],
          if (opciones.isEmpty)
            Text('No hay opciones disponibles.', style: TextStyle(
              color: paleta.onSurfaceVariant, fontSize: 12))
          else
            LayoutBuilder(builder: (context, limites) {
              final tarjetas = [
                for (final opcion in opciones.entries)
                  _TarjetaOpcionFve(
                    titulo: opcion.value,
                    descripcion: descripciones[opcion.key],
                    activo: seleccionado == opcion.key,
                    colores: paleta,
                    onTap: onChanged == null ? null : () {
                      if (seleccionado == opcion.key) return;
                      field.didChange(opcion.key);
                      onChanged!(opcion.key);
                    },
                  ),
              ];
              if (limites.maxWidth >= 850 && tarjetas.length > 1) {
                return Row(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (var i = 0; i < tarjetas.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: tarjetas[i]),
                  ]]);
              }
              return Column(children: [for (var i = 0; i < tarjetas.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                SizedBox(width: double.infinity, child: tarjetas[i]),
              ]]);
            }),
          if (field.hasError) ...[
            const SizedBox(height: 6),
            Text(field.errorText!, style: TextStyle(color: paleta.error, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

class _TarjetaOpcionFve extends StatelessWidget {
  final String titulo;
  final String? descripcion;
  final bool activo;
  final ColorScheme colores;
  final VoidCallback? onTap;

  const _TarjetaOpcionFve({required this.titulo, this.descripcion,
    required this.activo, required this.colores, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final amplia = descripcion != null && descripcion!.isNotEmpty;
    return Semantics(
      checked: activo,
      inMutuallyExclusiveGroup: true,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: BoxConstraints(minHeight: amplia ? 104 : 48),
          padding: EdgeInsets.all(amplia ? 15 : 12),
          decoration: BoxDecoration(
            color: activo ? colores.primary.withOpacity(.07) : colores.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: activo ? colores.primary :
              colores.onSurfaceVariant.withOpacity(.23), width: activo ? 1.8 : 1),
          ),
          child: Row(crossAxisAlignment: amplia ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              Icon(activo ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: activo ? colores.primary : colores.onSurfaceVariant, size: 22),
              const SizedBox(width: 11),
              Expanded(child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: TextStyle(color: colores.onSurface, fontSize: 14,
                    fontWeight: FontWeight.w700)),
                  if (amplia) ...[
                    const SizedBox(height: 6),
                    Text(descripcion!, style: TextStyle(color: colores.onSurfaceVariant,
                      fontSize: 12.5, height: 1.35)),
                  ],
                ])),
            ]),
        ),
      ),
    );
  }
}
