import 'package:finanzas_verdes/app/routes/subrutes/adminRoutes.dart';
import 'package:finanzas_verdes/app/routes/subrutes/asesorRoutes.dart';
import 'package:finanzas_verdes/controllers/ClientController.dart';
import 'package:finanzas_verdes/controllers/RolController.dart';
import 'package:finanzas_verdes/controllers/UserController.dart';
import 'package:finanzas_verdes/main.dart';
import 'package:finanzas_verdes/models/api/activoApi.dart';
import 'package:finanzas_verdes/models/api/fveInventarioApi.dart';
import 'package:finanzas_verdes/views/asesor/client/activo/fichaTecnicaVerdeActivo.dart';
import 'package:finanzas_verdes/models/api/clientApi.dart';
import 'package:finanzas_verdes/models/api/rolApi.dart';
import 'package:finanzas_verdes/models/api/userApi.dart';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/utils/WidgetsApp.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:finanzas_verdes/views/asesor/client/activo/takePhotoActivo.dart';
import 'package:finanzas_verdes/services/activo_analisis_segundo_plano.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';

class Newactivoasesor extends StatefulWidget {
  const Newactivoasesor({super.key});

  @override
  State<Newactivoasesor> createState() => _NewactivoasesorState();
}

class _NewactivoasesorState extends State<Newactivoasesor> {

  final _formKey = GlobalKey<FormState>();

  // ✅ CAMPOS MIPYME
  final nombreCtrl = TextEditingController();
  String tipoSeleccionado = 'Pendiente de identificar';
  final List<XFile> _fotos = [];
  final descripcionCtrl = TextEditingController();
  final marcaCtrl = TextEditingController();
  final modeloCtrl = TextEditingController();

  bool loading = false;
  int? _activoCreadoId;
  Map<String, dynamic>? _datosTecnicosFve;
  Map<String, dynamic>? _perfilUso;

  @override
  void initState() {
    super.initState();
    nombreCtrl.addListener(() { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    nombreCtrl.dispose();
    descripcionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(()=> Padding(
      padding: const EdgeInsets.all(8.0),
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
              Text("Registrar Activo",
                  style: GoogleFonts.poppins(fontSize: 18)),
              TextButton(
                  onPressed: (){
                    _submit();
                  },
                  child: Text("Guardar", style: TextStyle(fontSize: 18),)
              )
            ],
          ),

          const SizedBox(height: 10),

          Expanded(
            child: SingleChildScrollView(
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Global.container,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Form(
                    key: _formKey,
                    child: Column(
                      children: [

                        Text('Nombre y categoría: la IA los identificará al analizar las fotos.'),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Capturar fotografías consecutivas'),
                          onPressed: loading ? null : _capturarFotos,
                        ),
                        Text('${_fotos.length} fotografías listas para subir'),
                        if (_fotos.isNotEmpty) Wrap(spacing: 8, children: [
                          TextButton.icon(onPressed: () => setState(() => _fotos.clear()),
                            icon: const Icon(Icons.delete_outline), label: const Text('Quitar todas')),
                        ]),
                        const SizedBox(height: 12),

                        // El tipo se determina tras analizar imágenes, no se exige al asesor.
                        _input(marcaCtrl, "Marca", Icons.branding_watermark),
                        const SizedBox(height: 12),

                        _input(modeloCtrl, "Modelo", Icons.precision_manufacturing),
                        const SizedBox(height: 12),

                        _inputArea(descripcionCtrl, "Ejemplo: frecuencia de uso, reparaciones, daños, modificaciones, ubicación, antigüedad, etc.", Icons.description, "Observaciones del activo", required: false),
                        const SizedBox(height: 24),
                      ],
                    )
                ),
              ),
            ),
          ),
        ],
      ),
    ));
  }

  Widget _input(
      TextEditingController controller,
      String hint,
      IconData icon,
      {bool required = false,
        TextInputType keyboardType = TextInputType.text}) {

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(hint),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: Wapp.TextFieldDecoration(
            Global.primary,
            true,
            hint,
            icon,
          ),
        ),
      ],
    );
  }

  Future<void> _capturarFotos() async {
    List<XFile> tomadas = [];
    if (kIsWeb) {
      tomadas = await ImagePicker().pickMultiImage();
    } else {
      final resultado = await Navigator.push<List<XFile>>(context,
        MaterialPageRoute(builder: (_) => const Takephotoactivo()));
      tomadas = resultado ?? [];
    }
    if (mounted && tomadas.isNotEmpty) setState(() => _fotos.addAll(tomadas));
  }

  Future<void> _submit() async {
    if (loading || !_formKey.currentState!.validate()) return;
    if (_fotos.isEmpty) {
      Get.snackbar('Fotografías necesarias', 'Toma o selecciona las fotos para identificar el activo.');
      return;
    }
    setState(() => loading = true);

    try {
      final clientController = Get.find<ClientController>();

      final activo = _activoCreadoId != null
          ? await getActivoApi(idActivo: _activoCreadoId!)
          : await createActivoApi(
              nombre: 'Pendiente de identificar',
              tipo: 'Pendiente de identificar',
              descripcion: descripcionCtrl.text.isEmpty ? null : descripcionCtrl.text,
              idMipyme: clientController.Client['mipyme']['id_mipyme'],
              marca: marcaCtrl.text,
              modelo: modeloCtrl.text.isEmpty ? null : modeloCtrl.text,
              perfilUso: _perfilUso,
            );
      _activoCreadoId = (activo['id_activo'] as num).toInt();

      if (_datosTecnicosFve != null && activo["id_activo"] != null) {
        try {
          await guardarInventarioFveApi(
            idActivo: (activo["id_activo"] as num).toInt(),
            datosTecnicos: _datosTecnicosFve!,
          );
        } catch (e) {
          Get.snackbar("Información técnica",
            "Activo creado. Sus datos técnicos opcionales no pudieron guardarse: $e");
        }
      }

      final idActivo = (activo['id_activo'] as num).toInt();
      final fotosPendientes = List<XFile>.from(_fotos);
      int subidas = 0;
      for (final foto in fotosPendientes) {
        try {
          await uploadImagenActivoApi(
            idActivo: idActivo,
            createdBy: controller.User['id_usuario'],
            image: foto,
          );
          subidas++;
          if (mounted) setState(() => _fotos.remove(foto));
        } catch (e) {
          throw StateError('$subidas de ${fotosPendientes.length} fotos subidas. '
              'El activo ya existe con ID $idActivo. Reintenta para subir las restantes. Error: $e');
        }
      }
      // Antes de anunciar exito, verificar que el servidor devuelve
      // exactamente este activo con todas las fotos ya subidas.
      final guardado = await getActivoApi(idActivo: idActivo);
      final fotosEnServidor = guardado['imagenes'];
      if (int.tryParse('${guardado['id_activo'] ?? ''}') != idActivo ||
          fotosEnServidor is! List || fotosEnServidor.length < subidas) {
        throw StateError('Activo $idActivo creado, pero no se pudo confirmar '
            'la totalidad de las fotos en el servidor. Revisa el registro antes de reintentar.');
      }

      // Refrescar primero para que el activo provisional sea visible.
      await clientController.refreshClient();
      final revision = '${guardado['revision_registro'] ?? ''}';
      if (revision.isEmpty) {
        throw StateError('Activo $idActivo creado, pero sin revisión válida. '
            'Revisa el registro antes de reintentar.');
      }
      AnalisisActivoSegundoPlano.iniciar(
        idActivo: idActivo,
        revisionRegistro: revision,
        alFinalizar: () async { await clientController.refreshClient(); },
      );
      Get.snackbar('Activo guardado y verificado',
        'Activo $idActivo: $subidas fotos confirmadas. Identificación IA en curso.');

      if(activo["id_activo"] != null){
        controller.backPage();
      }


    } catch (e) {
      Get.snackbar(
        'Error',
        e.toString(),
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
    } finally {
      setState(() => loading = false);
    }
  }

  Widget _inputArea(
      TextEditingController controller,
      String hint,
      IconData icon,
      String label,
      {bool required = false,
        TextInputType keyboardType = TextInputType.text}) {

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          decoration: Wapp.TextFieldDecoration(
            Global.primary,
            true,
            hint,
            icon,
          ),
          maxLines: 3,
        ),
      ],
    );
  }
}
