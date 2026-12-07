import 'dart:io';
import 'package:finanzas_verdes/services/registro_revision.dart';

import 'package:finanzas_verdes/app/routes/subrutes/adminRoutes.dart';
import 'package:finanzas_verdes/app/routes/subrutes/asesorRoutes.dart';
import 'package:finanzas_verdes/controllers/ClientController.dart';
import 'package:finanzas_verdes/controllers/RolController.dart';
import 'package:finanzas_verdes/main.dart';
import 'package:finanzas_verdes/models/api/clientApi.dart';
import 'package:finanzas_verdes/models/api/consumoApi.dart';
import 'package:finanzas_verdes/models/api/planTrabajoApi.dart';
import 'package:finanzas_verdes/models/api/rolApi.dart';
import 'package:finanzas_verdes/models/api/userApi.dart';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/utils/WidgetsApp.dart';
import 'package:finanzas_verdes/utils/utils.dart';
import 'package:finanzas_verdes/views/asesor/client/consumo/takePhotoConsumo.dart';
import 'package:finanzas_verdes/views/asesor/client/plan_trabajo/newTareaAsesor.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

class Editplantrabajoasesor extends StatefulWidget {
  const Editplantrabajoasesor({super.key});

  @override
  State<Editplantrabajoasesor> createState() => _EditplantrabajoasesorState();
}

class _EditplantrabajoasesorState extends State<Editplantrabajoasesor> {
  final _formKey = GlobalKey<FormState>();

  final nombreCtrl = TextEditingController();
  final descripcionCtrl = TextEditingController();
  final fechaFinCtrl = TextEditingController();

  DateTime? fechaFin;

  bool loading = false;

  List tareas = [];
  final _revision = RegistroRevision();
  int? _planId;

  ClientController clientController = Get.find<ClientController>();

  @override
  void dispose() {
    nombreCtrl.dispose();
    descripcionCtrl.dispose();
    fechaFinCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    if (clientController.PlanTrabajo.isNotEmpty) {
      _planId = int.tryParse('${clientController.PlanTrabajo["id_plan_trabajo"]}');
      _revision.capture(clientController.PlanTrabajo["revision_registro"]);
      nombreCtrl.text =
          clientController.PlanTrabajo["nombre_plan_trabajo"] ?? '';
      descripcionCtrl.text = clientController.PlanTrabajo["descripcion"] ?? '';
      tareas = List.from(clientController.PlanTrabajo["tareas"]);
      final fecha = clientController.PlanTrabajo["fecha_fin"];

      if (fecha != null && fecha.toString().isNotEmpty) {
        fechaFin = DateTime.tryParse(fecha);

        fechaFinCtrl.text = Utils.formatFechaBonita(fecha);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: () {
                    controller.backPage();
                  },
                  borderRadius: BorderRadius.circular(15),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(CupertinoIcons.back),
                  ),
                ),
                Text(
                  "Editar plan de trabajo",
                  style: GoogleFonts.poppins(fontSize: 18),
                ),
                TextButton(
                  onPressed: loading
                      ? null
                      : () async {
                          await _submit();
                        },
                  child: Center(
                    child: loading
                        ? CircularProgressIndicator(color: Global.primary)
                        : Text(
                            'Guardar',
                            style: TextStyle(
                              color: Global.text,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Global.container,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    Wapp.input(nombreCtrl, "Nombre del plan", Icons.assignment),
                    const SizedBox(height: 12),

                    Wapp.inputArea(
                      descripcionCtrl,
                      "Descripción",
                      Icons.description,
                      required: false,
                    ),

                    SizedBox(height: 10),
                    Wapp.dateField(
                      context: context,
                      controller: fechaFinCtrl,
                      label: "Fecha límite",
                      initialDate: fechaFin,
                      onChanged: (date) {
                        fechaFin = date;
                      },
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: 10),
            InkWell(
              onTap: () async {
                final tarea = await openAddTareaModal();

                if (tarea != null) {
                  setState(() {
                    tareas.add(tarea);
                  });
                }
              },
              child: Container(
                padding: EdgeInsets.all(10),
                decoration: BoxDecoration(
                  border: Border.all(color: Global.primary),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(Icons.add),
                    SizedBox(width: 5),
                    Text("Agregar tarea"),
                  ],
                ),
              ),
            ),
            SizedBox(height: 10),
            Column(
              children: tareas.map((t) {
                return Container(
                  margin: EdgeInsets.symmetric(vertical: 5),
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Global.container,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t["nombre_tarea"],
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            if (t["descripcion"] != null)
                              Text(t["descripcion"]),
                            if (t["fecha_fin"] != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.calendar_month,
                                      size: 14,
                                      color: Colors.orange,
                                    ),

                                    const SizedBox(width: 4),

                                    Text(
                                      Utils.formatFechaBonita(t["fecha_fin"]),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Global.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.delete, color: Colors.red),
                        onPressed: () {
                          setState(() {
                            tareas.remove(t);
                          });
                        },
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    // Evita doble envío.
    if (loading) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    // La fecha límite debe existir.
    if (fechaFin == null) {
      Get.snackbar(
        'Fecha requerida',
        'Debes registrar la fecha límite del plan de trabajo.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    // No permitir que al editar se establezca
    // una fecha límite en el pasado.
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final selectedDate = DateTime(
      fechaFin!.year,
      fechaFin!.month,
      fechaFin!.day,
    );

    if (selectedDate.isBefore(today)) {
      Get.snackbar(
        'Fecha inválida',
        'La fecha límite del plan no puede estar en el pasado.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    setState(() {
      loading = true;
    });

    try {
      final clientController = Get.find<ClientController>();

      final result = await editPlanTrabajoApi(
        idPlanTrabajo: _planId ?? (throw StateError('No se pudo verificar el plan. Vuelve a abrirlo.')),
        revisionRegistro: _revision.requiredValue,
        nombrePlanTrabajo: nombreCtrl.text.trim(),
        descripcion: descripcionCtrl.text.trim(),
        fechaFin: Utils.fechaBackend(fechaFin!),
        updatedBy: controller.User["id_usuario"],
        tareas: tareas,
      );

      // Si backend rechazó el cambio, no refrescamos
      // ni cerramos la pantalla.
      if (result == null) {
        return;
      }

      await clientController.refreshClient();

      if (!mounted) {
        return;
      }

      controller.backPage();
    } catch (e) {
      Get.snackbar('Error', e.toString(), snackPosition: SnackPosition.BOTTOM);
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }
  }
}
