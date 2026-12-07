import 'package:finanzas_verdes/services/registro_revision.dart';
import 'package:file_picker/file_picker.dart';
import 'package:finanzas_verdes/app/routes/subrutes/adminRoutes.dart';
import 'package:finanzas_verdes/app/routes/subrutes/asesorRoutes.dart';
import 'package:finanzas_verdes/controllers/ClientController.dart';
import 'package:finanzas_verdes/controllers/RolController.dart';
import 'package:finanzas_verdes/controllers/UserController.dart';
import 'package:finanzas_verdes/main.dart';
import 'package:finanzas_verdes/models/api/clientApi.dart';
import 'package:finanzas_verdes/models/api/consumoApi.dart';
import 'package:finanzas_verdes/models/api/rolApi.dart';
import 'package:finanzas_verdes/models/api/userApi.dart';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/utils/WidgetsApp.dart';
import 'package:finanzas_verdes/utils/currency_formatter.dart';
import 'package:finanzas_verdes/utils/utils.dart';
import 'package:finanzas_verdes/utils/pegadoImagenEditor.dart';
import 'package:finanzas_verdes/views/asesor/client/consumo/takePhotoConsumo.dart';
import 'package:finanzas_verdes/views/asesor/client/consumo/viewGaleriaImagesConsumo.dart';
import 'package:finanzas_verdes/views/asesor/client/viewOneImageAsesorCliente.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'adjuntoFactura.dart';
import '../fve/visorPdfFveNativo.dart'
    if (dart.library.js_interop) '../fve/visorPdfFveWeb.dart';

class Editconsumoasesor extends StatefulWidget {
  const Editconsumoasesor({super.key});

  @override
  State<Editconsumoasesor> createState() => _EditconsumoasesorState();
}

class _EditconsumoasesorState extends State<Editconsumoasesor> {

  final _formKey = GlobalKey<FormState>();
  final _registroRevision = RegistroRevision();

  final tipoCtrl = TextEditingController();
  final proveedorCtrl = TextEditingController();
  final valorCtrl = TextEditingController();
  final tarifaCtrl = TextEditingController();
  final porcentajePagoCtrl = TextEditingController();
  final declaradoCtrl = TextEditingController();
  bool facturaPendiente = false;
  bool eraPendiente = false;
  bool get servicioVerde => tipoSeleccionado == 'Agua' || tipoSeleccionado == 'Energía';
  double? _decimal(String texto) => double.tryParse(texto.trim().replaceAll(',', '.'));
  String _cop(dynamic valor) {
    final n=num.tryParse('$valor');
    if(n==null)return '';
    final f=NumberFormat.decimalPattern('es_CO')..maximumFractionDigits=6;
    return f.format(n);
  }
  double? _parseCop(String texto)=>double.tryParse(texto.replaceAll('.', '').replaceAll(',', '.'));
  String _formatoConsumo(num valor) =>
      (NumberFormat.decimalPattern('es_CO')..maximumFractionDigits = 0).format(valor);

  double? _promedioHistorial() {
    final valores=consumosAnterioresCtrls.map((c)=>_decimal(c.text)).whereType<double>().toList();
    if(valores.isEmpty || valores.length>6) return null;
    return valores.reduce((a,b)=>a+b)/valores.length;
  }
  final consumoActualCtrl = TextEditingController();
  final consumoPromedioCtrl = TextEditingController();
  List<TextEditingController> consumosAnterioresCtrls = [];
  final List<TextEditingController> mesesAnterioresCtrls = [];
  final unidadCtrl = TextEditingController();
  final periodoInicioCtrl = TextEditingController();
  final periodoFinCtrl = TextEditingController();
  final observacionesCtrl = TextEditingController();
  PlatformFile? selectedDocument;

  final Set<int> deletingDocumentIds = <int>{};
  bool _abriendoDocumento = false;

  bool analyzingWithAI = false;

  DateTime? fechaInicio;
  DateTime? fechaFin;


  String? tipoSeleccionado;

  List<String> tipos = ["Agua", "Energía", "Gas"];

  bool loading = false;

  final clientController = Get.find<ClientController>();

  XFile? selectedImage;
  bool uploadingImage = false;
  bool isDocumentSelected = false;

  @override
  void dispose() {
    tipoCtrl.dispose();
    proveedorCtrl.dispose();
    valorCtrl.dispose();
    tarifaCtrl.dispose();
    porcentajePagoCtrl.dispose();
    for (final c in mesesAnterioresCtrls) { c.dispose(); }
    declaradoCtrl.dispose();
    consumoActualCtrl.dispose();
    consumoPromedioCtrl.dispose();
    unidadCtrl.dispose();
    periodoInicioCtrl.dispose();
    periodoFinCtrl.dispose();
    observacionesCtrl.dispose();

    for (final fieldController
    in consumosAnterioresCtrls) {
      fieldController.dispose();
    }

    super.dispose();
  }

  void _markAsChanged() {
    if (!controller.hasUnsavedChanges.value) {
      setState(() {
        controller.hasUnsavedChanges.value = true;
      });
    }
  }

  void _actualizarVista() {
    _markAsChanged();
    if (mounted) setState(() {});
  }

  void _cargarHistorial(dynamic consumption) {
    for (final c in consumosAnterioresCtrls) { c.dispose(); }
    for (final c in mesesAnterioresCtrls) { c.dispose(); }
    consumosAnterioresCtrls = [];
    mesesAnterioresCtrls.clear();
    if (consumption is! Map || consumption['anteriores'] is! List) return;
    final valores = consumption['anteriores'] as List;
    final meses = consumption['meses_anteriores'];
    for (var i = 0; i < valores.length; i++) {
      final valor = TextEditingController(text: '${valores[i]}');
      final mes = TextEditingController(text: meses is List && meses.length == valores.length ? meses[i]?.toString() ?? '' : '');
      valor.addListener(_actualizarVista);
      mes.addListener(_actualizarVista);
      consumosAnterioresCtrls.add(valor);
      mesesAnterioresCtrls.add(mes);
    }
  }

  bool _mesValido(String mes) => RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(mes) && !mes.startsWith('0000');
  String _mesVisible(String mes) {
    if (!_mesValido(mes)) return 'Sin mes';
    const nombres = ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];
    return '${nombres[int.parse(mes.substring(5))-1]} ${mes.substring(0,4)}';
  }

  @override
  void initState() {
    super.initState();

    final invoice = clientController.Consumo;
    _registroRevision.capture(invoice['revision_registro']);
    final consumption = invoice["consumo"];

    tipoSeleccionado =
        invoice["tipo"]?.toString() ?? 'Agua';

    proveedorCtrl.text =
        invoice["proveedor"]?.toString() ?? '';

    valorCtrl.text = invoice["valor"] == null ? '' : _cop(invoice["valor"]);
    tarifaCtrl.text = invoice["costo_unitario"]?.toString() ?? '';
    porcentajePagoCtrl.text = consumption is Map ? consumption['porcentaje_pago']?.toString() ?? '100' : '100';
    eraPendiente = consumption is Map && consumption['factura_pendiente'] == true;
    facturaPendiente = eraPendiente;
    declaradoCtrl.text = consumption is Map && consumption['valor_mensual_declarado'] != null
        ? _cop(consumption['valor_mensual_declarado']) : '';

    unidadCtrl.text =
        invoice["unidad"]?.toString() ?? '';

    observacionesCtrl.text =
        invoice["observaciones"]?.toString() ?? '';

    if (consumption is Map) {
      consumoActualCtrl.text =
          consumption["actual"]?.toString() ?? '';

      consumoPromedioCtrl.text =
          consumption["promedio"]?.toString() ?? '';


    }

    _cargarHistorial(consumption);

    final start = invoice["periodo_inicio"];
    final end = invoice["periodo_fin"];

    if (start != null &&
        start.toString().isNotEmpty) {
      fechaInicio =
          DateTime.tryParse(start.toString());

      periodoInicioCtrl.text =
          Utils.formatFechaBonita(
            start.toString(),
          );
    }

    if (end != null &&
        end.toString().isNotEmpty) {
      fechaFin = DateTime.tryParse(
        end.toString(),
      );

      periodoFinCtrl.text =
          Utils.formatFechaBonita(
            end.toString(),
          );
    }

    tipoCtrl.addListener(_markAsChanged);
    proveedorCtrl.addListener(_markAsChanged);
    valorCtrl.addListener(_actualizarVista);
    porcentajePagoCtrl.addListener(_actualizarVista);
    tarifaCtrl.addListener(_markAsChanged);
    declaradoCtrl.addListener(_markAsChanged);
    consumoActualCtrl.addListener(_actualizarVista);
    consumoPromedioCtrl.addListener(_actualizarVista);
    unidadCtrl.addListener(_actualizarVista);
    periodoInicioCtrl.addListener(_markAsChanged);
    periodoFinCtrl.addListener(_actualizarVista);
    observacionesCtrl.addListener(_markAsChanged);
  }

  @override
  Widget build(BuildContext context) {
    final bool isNewInvoice =
        clientController.Consumo["id_consumo"] == null;

    return PegadoImagenEditor(
      activo: _editorFacturaActivo,
      onImagen: _pegarImagen,
      onError: (mensaje) => Get.snackbar('Error', mensaje,
          snackPosition: SnackPosition.BOTTOM),
      child: Obx(() {
      final _ = controller.isDark.value;
      return LayoutBuilder(
        builder: (context, constraints) {
          final bool isDesktop =
              constraints.maxWidth >= 1000;

          return Column(
            children: [
              _PremiumHeader(
                title: isNewInvoice
                    ? 'Nueva factura'
                    : 'Editar factura',
                hasUnsavedChanges:
                controller.hasUnsavedChanges.value,
                loading: loading,
                onBack: () {
                  if (!uploadingImage) controller.backPage();
                },
                onSave: (loading || uploadingImage || analyzingWithAI) ? null : _submit,
              ),

              const Divider(height: 1),

              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    isDesktop ? 28 : 14,
                    20,
                    isDesktop ? 28 : 14,
                    MediaQuery.paddingOf(context).bottom + 100,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 1440,
                      ),
                      child: isDesktop
                          ? Row(
                        crossAxisAlignment:
                        CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 7,
                            child: _buildMainForm(
                              isDesktop: true,
                            ),
                          ),
                          const SizedBox(width: 20),
                          SizedBox(
                            width: 390,
                            child: _buildSidePanel(),
                          ),
                        ],
                      )
                          : Column(
                        children: [
                          _buildMainForm(
                            isDesktop: false,
                          ),
                          const SizedBox(height: 16),
                          _buildSidePanel(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
      }),
    );
  }

  Widget _input(
      TextEditingController controller,
      String hint,
      IconData icon, {
        bool required = false,
        TextInputType keyboardType = TextInputType.text,
      }) {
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
          validator: required
              ? (v) => (v == null || v.trim().isEmpty)
              ? 'Campo obligatorio'
              : null
              : null,
        ),
      ],
    );
  }

  Widget _inputNumber(
      TextEditingController controller,
      String hint,
      IconData icon, {
        bool required = false,
        bool readOnly = false,
        TextInputType keyboardType = TextInputType.text,
      }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(hint),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          readOnly: readOnly,
          decoration: Wapp.TextFieldDecoration(
            Global.primary,
            true,
            hint,
            icon,
          ),
          inputFormatters: [
            TextInputFormatter.withFunction((oldValue,newValue) => RegExp(r'^\d*(?:[.,]\d*)?$').hasMatch(newValue.text) ? newValue : oldValue),
          ],
          validator: (v) {
            if (v == null || v.trim().isEmpty) return required ? 'Campo obligatorio' : null;
            final n = _decimal(v);
            return n == null || !n.isFinite || n < 0 ? 'Ingrese un número válido' : null;
          },
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (loading || uploadingImage || analyzingWithAI) return;
    if (!_formKey.currentState!.validate()) return;
    final pendiente = servicioVerde && facturaPendiente;
    final declaracion = declaradoCtrl.text.trim().isEmpty ? null : _parseCop(declaradoCtrl.text);
    if (pendiente && (declaracion == null || !declaracion.isFinite || declaracion < 0)) {
      Get.snackbar('Dato requerido', 'Registre el valor mensual aproximado.'); return;
    }
    if (!pendiente && fechaInicio != null && fechaFin != null && fechaInicio!.isAfter(fechaFin!)) {
      Get.snackbar('Periodo incorrecto', 'La fecha inicial no puede ser posterior a la final.'); return;
    }
    final actuales = <double>[];
    final meses = <String?>[];
    final vistos = <String>{};
    final porcentaje = _decimal(porcentajePagoCtrl.text);
    if (!pendiente) {
      if (servicioVerde && (porcentaje == null || !porcentaje.isFinite || porcentaje < 0 || porcentaje > 100)) {
        Get.snackbar('Dato incorrecto', 'El porcentaje de pago debe estar entre 0 y 100.'); return;
      }
      for (var i = 0; i < consumosAnterioresCtrls.length; i++) {
        final valorMes = _decimal(consumosAnterioresCtrls[i].text);
        final mes = mesesAnterioresCtrls[i].text.trim();
        if (mes.isNotEmpty && (valorMes == null || !_mesValido(mes) || !vistos.add(mes))) {
          Get.snackbar('Historial incorrecto', 'Revise el consumo y el mes (AAAA-MM), sin repetir meses.'); return;
        }
        if (valorMes != null) { actuales.add(valorMes); meses.add(mes.isEmpty ? null : mes); }
      }
    }
    final promedio = _promedioHistorial() ?? _decimal(consumoPromedioCtrl.text);
    final costo = _decimal(tarifaCtrl.text);
    final valor = valorCtrl.text.trim().isEmpty ? null : _parseCop(valorCtrl.text);
    final existente = clientController.Consumo['id_consumo'];
    setState(() => loading = true);
    try {
      if (existente == null) {
        final id = await createConsumoApi(
          tipo: tipoSeleccionado!, idMipyme: clientController.Client['mipyme']['id_mipyme'],
          createdBy: controller.User['id_usuario'],
          facturaPendiente: pendiente, valorMensualDeclarado: pendiente ? declaracion : null,
          porcentajePago: !pendiente && servicioVerde ? porcentaje : null,
          mesesAnteriores: pendiente ? null : meses,
          proveedor: pendiente ? null : proveedorCtrl.text.trim(),
          periodo_inicio: pendiente ? null : fechaBackend(fechaInicio), periodo_fin: pendiente ? null : fechaBackend(fechaFin),
          valor: pendiente ? null : valor, costoUnitario: pendiente ? null : costo,
          consumoActual: pendiente ? null : _decimal(consumoActualCtrl.text), consumoPromedio: pendiente ? null : promedio,
          consumoAnteriores: pendiente ? null : actuales, unidad: pendiente ? null : unidadCtrl.text.trim(),
          observaciones: observacionesCtrl.text.trim(),
        );
        if(id <= 0) throw Exception('No se pudo registrar el consumo.');
      } else {
        // If still pending, keep data that may have been extracted after attaching evidence.
        final previo=clientController.Consumo;
        final c=previo['consumo'] is Map ? previo['consumo'] as Map : <String,dynamic>{};
        await updateConsumoApi(
          idConsumo: existente, revisionRegistro: _registroRevision.requiredValue, updatedBy: controller.User['id_usuario'],
          tipo: tipoSeleccionado, facturaPendiente: pendiente,
          actualizarPorcentajePago: !pendiente && servicioVerde,
          porcentajePago: !pendiente && servicioVerde ? porcentaje : null,
          mesesAnteriores: pendiente ? null : meses,
          valorMensualDeclarado: pendiente ? declaracion : null,
          proveedor: pendiente ? previo['proveedor']?.toString() : proveedorCtrl.text.trim(),
          periodo_inicio: pendiente ? fechaBackend(DateTime.tryParse('${previo['periodo_inicio']??''}')) : fechaBackend(fechaInicio),
          periodo_fin: pendiente ? fechaBackend(DateTime.tryParse('${previo['periodo_fin']??''}')) : fechaBackend(fechaFin),
          unidad: pendiente ? previo['unidad']?.toString() : unidadCtrl.text.trim(),
          observaciones: observacionesCtrl.text.trim(),
          valor: pendiente ? _decimal('${previo['valor']??''}') : valor,
          costoUnitario: pendiente ? _decimal('${previo['costo_unitario']??''}') : costo,
          consumoActual: pendiente ? _decimal('${c['actual']??''}') : _decimal(consumoActualCtrl.text),
          consumoPromedio: pendiente ? _decimal('${c['promedio']??''}') : promedio,
          consumoAnteriores: pendiente ? (c['anteriores'] is List ? (c['anteriores'] as List).map((v)=>_decimal('$v')).whereType<double>().toList() : null) : actuales,
        );
      }
      await clientController.refreshClient();
      controller.hasUnsavedChanges.value = false;
      controller.backPage();
    } catch (e) {
      Get.snackbar('Error', e.toString(), snackPosition: SnackPosition.BOTTOM);
    } finally { if(mounted) setState(() => loading = false); }
  }

  Future<void> pickImage() async {
    final picker = ImagePicker();

    final image = await picker.pickImage(
      source: ImageSource.gallery,
    );

    if (image != null && _editorFacturaActivo() && !uploadingImage && !loading && !analyzingWithAI) {
      setState(() {
        selectedImage = image;
        selectedDocument = null;
        isDocumentSelected = false;
        controller.hasUnsavedChanges.value = true;
      });
    }
  }


  Future<void> takePhoto() async {
    if (kIsWeb) {
      // ✅ Web sigue igual
      final picker = ImagePicker();

      final image = await picker.pickImage(
        source: ImageSource.gallery,
      );

      if (image != null && _editorFacturaActivo() && !uploadingImage && !loading && !analyzingWithAI) {
        setState(() {
          selectedImage = image;
          selectedDocument = null;
          isDocumentSelected = false;
          controller.hasUnsavedChanges.value = true;
        });
      }

    } else {
      final image = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Takephotoconsumo(),
        ),
      );

      if (image != null && _editorFacturaActivo() && !uploadingImage && !loading && !analyzingWithAI) {
        setState(() {
          selectedImage = image;
          selectedDocument = null;
          isDocumentSelected = false;
          controller.hasUnsavedChanges.value = true;
        });
      }
    }
  }


  Widget _button(String text, IconData icon, VoidCallback onTap, Color color) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        height: 50,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(15),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Colors.white),
            const SizedBox(width: 8),
            Text(
              text,
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget DatosConsumosWidget(Map<String, dynamic>? datos) {
    if (datos == null || datos.isEmpty) {
      return Center(child: Text("Sin información disponible"));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: datos.entries.map((entry) {
        return buildItem(entry.key, entry.value);
      }).toList(),
    );
  }

  Future<void> confirmDeleteConsumo() async {
    final result = await Get.dialog<bool>(
      Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [

              Icon(Icons.warning_amber_rounded, size: 50, color: Colors.red),

              SizedBox(height: 10),

              Text(
                "¿Estás seguro de eliminar esta factura?",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),

              SizedBox(height: 10),

              Text(
                "Esta acción solo se podrá revertir con un administrador.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13),
              ),

              SizedBox(height: 20),

              Row(
                children: [

                  /// ✅ CANCELAR
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Get.back(result: false),
                      child: Text("Cancelar", style: TextStyle(color: Global.text),),
                    ),
                  ),

                  SizedBox(width: 10),

                  /// ✅ CONFIRMAR
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                      ),
                      onPressed: () => Get.back(result: true),
                      child: Text("Eliminar", style: TextStyle(color: Colors.white),),
                    ),
                  ),
                ],
              )
            ],
          ),
        ),
      ),
    );
    if (result == true) {
      await deleteConsumoApi(
        idConsumo: Get.find<ClientController>().Consumo["id_consumo"],
      );

      clientController.setConsumo({});
      clientController.refreshClient();
      controller.backPage();
    }
  }

  Future<void> _pickDate(TextEditingController controller) async {

    DateTime initialDate = DateTime.now();

    if (controller.text.isNotEmpty) {
      try {
        initialDate = DateTime.parse(controller.text);
      } catch (_) {}
    }

    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (selected != null) {

      if (controller == periodoInicioCtrl) {
        fechaInicio = selected;
      } else if (controller == periodoFinCtrl) {
        fechaFin = selected;
      }

      controller.text = Utils.formatFechaBonita(
        selected.toIso8601String(),
      );
    }
  }

  Widget _dateField(
      TextEditingController controller,
      String label,
      ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        TextFormField(
          controller: controller,
          readOnly: true,
          onTap: () => _pickDate(controller),
          decoration: Wapp.TextFieldDecoration(
            Global.primary,
            true,
            label,
            Icons.calendar_today,
          ).copyWith(
            suffixIcon: IconButton(
              icon: const Icon(Icons.calendar_month),
              onPressed: () => _pickDate(controller),
            ),
          ),
        ),
      ],
    );
  }

  String? fechaBackend(DateTime? fecha) {

    if (fecha == null) return null;

    return
      '${fecha.year}-'
          '${fecha.month.toString().padLeft(2, '0')}-'
          '${fecha.day.toString().padLeft(2, '0')}';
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

  Widget _inputMoney(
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
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            ThousandsFormatter(),
          ],
        ),
      ],
    );
  }

  Future<void> pickDocument() async {
    final List<PlatformFile>? result =
    await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'csv',
      ],
    );

    if (result != null && result.isNotEmpty && _editorFacturaActivo() && !uploadingImage && !loading && !analyzingWithAI) {
      setState(() {
        selectedDocument = result.first;
        selectedImage = null;
        isDocumentSelected = true;
        controller.hasUnsavedChanges.value = true;
      });
    }
  }


  Widget _documentIcon(String? ext) {

    ext =
        (ext ?? "")
            .toLowerCase();

    switch (ext) {

      case "pdf":
        return Icon(
          Icons.picture_as_pdf,
          color: Colors.red,
        );

      case "xls":
      case "xlsx":
        return Icon(
          Icons.table_chart,
          color: Colors.green,
        );

      case "doc":
      case "docx":
        return Icon(
          Icons.description,
          color: Colors.blue,
        );

      default:
        return Icon(
          Icons.insert_drive_file,
        );

    }
  }

  Future<void> _guardarAdjunto(AdjuntoFactura adjunto) async {
    await FilePicker.saveFile(
      dialogTitle: 'Guardar documento adjunto',
      fileName: adjunto.nombre,
      bytes: adjunto.bytes,
      mimeType: adjunto.mime,
      type: FileType.custom,
      allowedExtensions: [adjunto.extension],
    );
  }

  Future<void> openDocumento(Map<String, dynamic> doc) async {
    if (_abriendoDocumento) return;
    setState(() => _abriendoDocumento = true);
    try {
      final adjunto = await descargarAdjuntoFactura(
        doc,
        baseUrl: Global.baseUrl,
        autorizacion: Utils.imageHeaders['Authorization'] ?? '',
      );
      if (!mounted) return;
      if (adjunto.extension != 'pdf') {
        await _guardarAdjunto(adjunto);
        return;
      }
      await Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (contextoVisor) => Scaffold(
          appBar: AppBar(
            title: Text(adjunto.nombre, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Descargar documento',
                icon: const Icon(Icons.download_rounded),
                onPressed: () async {
                  try {
                    await _guardarAdjunto(adjunto);
                  } catch (_) {
                    if (!contextoVisor.mounted) return;
                    ScaffoldMessenger.of(contextoVisor).showSnackBar(
                      const SnackBar(content: Text('No fue posible guardar el documento.')),
                    );
                  }
                },
              ),
            ],
          ),
          body: VisorPdfFve(bytes: adjunto.bytes, nombreArchivo: adjunto.nombre),
        ),
      ));
    } finally {
      if (mounted) setState(() => _abriendoDocumento = false);
    }
  }

  Widget _buildFacturaPendienteCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Global.primary.withOpacity(facturaPendiente ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Global.primary, width: 1.5),
      ),
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        secondary: Icon(Icons.receipt_long_rounded, color: Global.primary, size: 28),
        title: Text(
          'Factura pendiente',
          style: GoogleFonts.poppins(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: Global.text,
          ),
        ),
        subtitle: Text(
          'Activa esta opción si el cliente no tiene la factura.',
          style: GoogleFonts.poppins(fontSize: 13, color: Global.textSecondary),
        ),
        activeColor: Global.primary,
        value: facturaPendiente,
        onChanged: uploadingImage ? null : (v) { setState(()=>facturaPendiente=v); _markAsChanged(); },
      ),
    );
  }

  Widget _buildMainForm({required bool isDesktop,}) {
    return Form(
      key: _formKey,
      child: Column(
        children: [
          if (servicioVerde && (eraPendiente || clientController.Consumo['id_consumo'] == null)) ...[
            _buildFacturaPendienteCard(),
            const SizedBox(height: 16),
          ],
          _SectionCard(
            title: 'Datos de la factura',
            subtitle:
            'Información principal del documento',
            icon: Icons.receipt_long_rounded,
            color: Global.primary,
            child: _buildInvoiceFields(isDesktop),
          ),

          if (!facturaPendiente) ...[
          const SizedBox(height: 16),

          _SectionCard(
            title: 'Información de consumo',
            subtitle:
            'Lecturas actuales, promedio e histórico',
            icon: Icons.analytics_outlined,
            color: const Color(0xFF2196F3),
            child: _buildConsumptionFields(
              isDesktop,
            ),
          ),

          const SizedBox(height: 16),

          _SectionCard(
            title: 'Periodo y observaciones',
            subtitle:
            'Vigencia e información complementaria',
            icon: Icons.calendar_month_rounded,
            color: const Color(0xFFF5A000),
            child: _buildPeriodFields(isDesktop),
          ),
          ],

          if (clientController.Consumo["id_consumo"] !=
              null) ...[
            const SizedBox(height: 24),
            _buildDangerZone(),
          ],
        ],
      ),
    );
  }

  Widget _responsiveFields({required bool isDesktop, required List<Widget> children,}) {
    if (!isDesktop) {
      return Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              const SizedBox(height: 14),
          ],
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < children.length; i++) ...[
          Expanded(child: children[i]),
          if (i < children.length - 1)
            const SizedBox(width: 14),
        ],
      ],
    );
  }

  Widget _buildConsumptionFields(bool isDesktop) {
    return Column(
      children: [
        _responsiveFields(
          isDesktop: isDesktop,
          children: [
            _inputNumber(
              consumoActualCtrl,
              'Consumo actual',
              Icons.bolt_rounded,
              keyboardType:
              const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            if (_promedioHistorial() == null)
              _inputNumber(consumoPromedioCtrl, 'Consumo promedio', Icons.analytics_outlined,
                keyboardType: const TextInputType.numberWithOptions(decimal:true)),
          ],
        ),

        const SizedBox(height: 18),

        _buildGraficoConsumos(),
        const SizedBox(height: 12),
        _buildPreviousConsumptions(),
      ],
    );
  }

  Widget _buildPeriodFields(bool isDesktop) {
    return Column(
      children: [
        _responsiveFields(
          isDesktop: isDesktop,
          children: [
            _dateField(
              periodoInicioCtrl,
              'Fecha de inicio',
            ),
            _dateField(
              periodoFinCtrl,
              'Fecha de finalización',
            ),
          ],
        ),

        const SizedBox(height: 14),

        _inputArea(
          observacionesCtrl,
          'Incluya frecuencia de uso, daños, reparaciones o información relevante.',
          Icons.description_outlined,
          'Observaciones',
        ),
      ],
    );
  }

  Widget _buildGraficoConsumos() {
    final puntos = <MapEntry<String,double>>[];
    for (var i = 0; i < consumosAnterioresCtrls.length; i++) {
      final v = _decimal(consumosAnterioresCtrls[i].text);
      if (v == null || !v.isFinite || v < 0) continue;
      final mes = mesesAnterioresCtrls[i].text.trim();
      puntos.add(MapEntry(_mesValido(mes) ? _mesVisible(mes) : 'Sin mes ${i+1}', v));
    }
    final actual = _decimal(consumoActualCtrl.text);
    final tieneActual = actual != null && actual.isFinite && actual >= 0;
    if (tieneActual) {
      final fin = fechaFin;
      puntos.add(MapEntry(fin == null ? 'Actual' : '${_mesVisible(DateFormat('yyyy-MM').format(fin))}\nActual', actual!));
    }
    if (puntos.isEmpty) return const SizedBox.shrink();
    final promedio = _promedioHistorial() ?? _decimal(consumoPromedioCtrl.text);
    return _GraficoHistorialFactura(
      puntos: puntos,
      tieneActual: tieneActual,
      promedio: promedio != null && promedio.isFinite && promedio >= 0
          ? promedio : null,
      unidad: unidadCtrl.text.trim(),
      formato: _formatoConsumo,
    );
  }

  Widget _buildPreviousConsumptions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Consumos anteriores',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Global.text,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () {
                final newController =
                TextEditingController();

                newController.addListener(_actualizarVista);
                final mes = TextEditingController()..addListener(_actualizarVista);
                setState(() {
                  consumosAnterioresCtrls.add(newController);
                  mesesAnterioresCtrls.add(mes);
                });

                _markAsChanged();
              },
              icon: const Icon(
                Icons.add_rounded,
                size: 18,
              ),
              label: const Text('Agregar'),
            ),
          ],
        ),

        const SizedBox(height: 8),

        if (consumosAnterioresCtrls.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Global.bg.withOpacity(0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Global.text.withOpacity(0.07),
              ),
            ),
            child: Text(
              'No hay consumos anteriores registrados.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Global.text.withOpacity(0.55),
              ),
            ),
          )
        else
          ...List.generate(
            consumosAnterioresCtrls.length,
                (index) {
              return Padding(
                padding: const EdgeInsets.only(
                  bottom: 10,
                ),
                child: Row(
                  children: [
                    Expanded(child: TextFormField(
                      controller: mesesAnterioresCtrls[index],
                      decoration: Wapp.TextFieldDecoration(Global.primary, true, 'Mes (AAAA-MM)', Icons.calendar_month_outlined),
                      inputFormatters: [LengthLimitingTextInputFormatter(7), FilteringTextInputFormatter.allow(RegExp(r'[0-9-]'))],
                      validator: (v) => v==null || v.trim().isEmpty || _mesValido(v.trim()) ? null : 'Use AAAA-MM',
                    )),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller:
                        consumosAnterioresCtrls[index],
                        keyboardType:
                        const TextInputType
                            .numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          TextInputFormatter.withFunction((oldValue,newValue) => RegExp(r'^\d*(?:[.,]\d*)?$').hasMatch(newValue.text) ? newValue : oldValue),
                        ],
                        validator: (v) { if(v==null||v.trim().isEmpty)return null; final n=_decimal(v); return n==null||!n.isFinite||n<0?'Ingrese un número válido':null; },
                        decoration:
                        Wapp.TextFieldDecoration(
                          Global.primary,
                          true,
                          'Consumo ${index + 1}',
                          Icons.history_rounded,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () {
                        final removed =
                        consumosAnterioresCtrls
                            .removeAt(index);

                        removed.dispose();
                        mesesAnterioresCtrls.removeAt(index).dispose();
                        _markAsChanged();

                        setState(() {});
                      },
                      tooltip: 'Eliminar consumo',
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.red,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildSidePanel() {
    if(facturaPendiente)return const SizedBox.shrink();
    return Column(
      children: [
        _buildAiCard(),
        const SizedBox(height: 16),
        _buildEvidenceUploader(),
        const SizedBox(height: 16),
        _buildExistingFiles(),
      ],
    );
  }

  Widget _buildAiCard() {
    final archivos =
        clientController.Consumo["imagenes"] ?? [];

    final String aiObservation =
    (clientController.Consumo["observacion_ia"] ?? '')
        .toString()
        .trim();

    final bool canAnalyze =
        clientController.Consumo["id_consumo"] != null &&
            archivos.isNotEmpty;

    return _SectionCard(
      title: 'Análisis con IA',
      subtitle:
      'Identificación automática de datos y hallazgos',
      icon: Icons.auto_awesome_rounded,
      color: const Color(0xFF8E44C2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (aiObservation.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 26,
              ),
              decoration: BoxDecoration(
                color: Global.bg.withOpacity(0.55),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Global.text.withOpacity(0.07),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.auto_awesome_outlined,
                    size: 34,
                    color: Global.text.withOpacity(0.35),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No hay observaciones generadas',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Global.text.withOpacity(0.65),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    canAnalyze
                        ? 'Puedes analizar la factura utilizando la evidencia adjunta.'
                        : 'Primero guarda la factura y adjunta una evidencia.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: Global.text.withOpacity(0.48),
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF8E44C2)
                    .withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF8E44C2)
                      .withOpacity(0.15),
                ),
              ),
              child: Text(
                aiObservation,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  height: 1.5,
                  color: Global.text.withOpacity(0.78),
                ),
              ),
            ),

          const SizedBox(height: 14),

          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              onPressed: canAnalyze && !analyzingWithAI && !uploadingImage && !loading
                  ? _analyzeConsumption
                  : null,
              icon: analyzingWithAI
                  ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(
                Icons.auto_awesome_rounded,
                size: 19,
              ),
              label: Text(
                analyzingWithAI
                    ? 'Analizando...'
                    : 'Analizar factura con IA',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                const Color(0xFF8E44C2),
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                Global.text.withOpacity(0.10),
                disabledForegroundColor:
                Global.text.withOpacity(0.35),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _analyzeConsumption() async {
    if (uploadingImage || loading || analyzingWithAI) return;
    final idConsumo =
    clientController.Consumo["id_consumo"];

    final archivos =
        clientController.Consumo["imagenes"] ?? [];

    if (idConsumo == null) {
      Get.snackbar(
        'Factura sin guardar',
        'Guarde la factura antes de analizarla.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    if (archivos.isEmpty) {
      Get.snackbar(
        'Sin evidencia',
        'Adjunte una imagen o documento para analizar.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    setState(() {
      analyzingWithAI = true;
    });

    try {
      await analizarConsumoApi(
        revisionRegistro: _registroRevision.requiredValue,
        idConsumo: idConsumo,
      );

      await clientController.refreshConsumo();
      await clientController.refreshClient();

      _synchronizeForm();
      if(eraPendiente && mounted) setState(()=>facturaPendiente=false);

      final guardado = clientController.Consumo['consumo'];
      final porcentajeGuardado = guardado is Map
          ? _decimal('${guardado['porcentaje_pago'] ?? '100'}')
          : 100.0;
      controller.hasUnsavedChanges.value = eraPendiente ||
          (servicioVerde && _decimal(porcentajePagoCtrl.text) != porcentajeGuardado);

      Get.snackbar(
        'Análisis completado',
        'La factura fue analizada correctamente.',
        snackPosition: SnackPosition.BOTTOM,
      );
    } catch (error) {
      Get.snackbar(
        'Error en el análisis',
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      if (mounted) {
        setState(() {
          analyzingWithAI = false;
        });
      }
    }
  }

  void _synchronizeForm() {
    final invoice = clientController.Consumo;
    _registroRevision.capture(invoice['revision_registro']);
    final consumption = invoice["consumo"];

    proveedorCtrl.text =
        invoice["proveedor"]?.toString() ?? '';

    valorCtrl.text = invoice["valor"] == null ? '' : _cop(invoice["valor"]);
    tarifaCtrl.text = invoice["costo_unitario"]?.toString() ?? '';

    eraPendiente = consumption is Map && consumption['factura_pendiente'] == true;
    facturaPendiente = eraPendiente;
    declaradoCtrl.text = consumption is Map && consumption['valor_mensual_declarado'] != null
        ? _cop(consumption['valor_mensual_declarado']) : '';

    unidadCtrl.text =
        invoice["unidad"]?.toString() ?? '';

    observacionesCtrl.text =
        invoice["observaciones"]?.toString() ?? '';

    tipoSeleccionado =
        invoice["tipo"]?.toString() ?? 'Agua';

    if (consumption is Map) {
      consumoActualCtrl.text =
          consumption["actual"]?.toString() ?? '';

      consumoPromedioCtrl.text =
          consumption["promedio"]?.toString() ?? '';


    }

    _cargarHistorial(consumption);

    final start = invoice["periodo_inicio"];
    final end = invoice["periodo_fin"];

    fechaInicio = start == null
        ? null
        : DateTime.tryParse(start.toString());

    fechaFin = end == null
        ? null
        : DateTime.tryParse(end.toString());

    periodoInicioCtrl.text = start == null
        ? ''
        : Utils.formatFechaBonita(
      start.toString(),
    );

    periodoFinCtrl.text = end == null
        ? ''
        : Utils.formatFechaBonita(
      end.toString(),
    );

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _openConsumptionGallery(List<Map<String, dynamic>> images, int index,) async {
    final bool changed = await openGaleriaConsumo(
      images,
      index,
    );

    if (!changed || !mounted) {
      return;
    }

    setState(() {});
  }

  Widget _buildEvidenceUploader() {
    final bool hasSelection =
        selectedImage != null ||
            selectedDocument != null;

    return _SectionCard(
      title: 'Adjuntar evidencia',
      subtitle:
      'Imágenes o documentos de la factura',
      icon: Icons.cloud_upload_outlined,
      color: const Color(0xFF2196F3),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(
              minHeight: 150,
              maxHeight: 260,
            ),
            decoration: BoxDecoration(
              color: Global.bg.withOpacity(0.55),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: hasSelection
                    ? Global.primary.withOpacity(0.35)
                    : Global.text.withOpacity(0.10),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: _buildSelectedFilePreview(),
          ),

          const SizedBox(height: 14),

          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _evidenceSourceButton(
                label: 'Galería',
                icon: Icons.image_outlined,
                onPressed:
                (uploadingImage || loading || analyzingWithAI) ? null : pickImage,
              ),
              _evidenceSourceButton(
                label: 'Cámara',
                icon: Icons.camera_alt_outlined,
                onPressed:
                (uploadingImage || loading || analyzingWithAI) ? null : takePhoto,
              ),
              _evidenceSourceButton(
                label: 'Documento',
                icon: Icons.description_outlined,
                onPressed:
                (uploadingImage || loading || analyzingWithAI) ? null : pickDocument,
              ),
            ],
          ),

          if (hasSelection) ...[
            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: (uploadingImage || loading || analyzingWithAI)
                          ? null
                          : _uploadSelectedEvidence,
                      icon: uploadingImage
                          ? const SizedBox(
                        width: 17,
                        height: 17,
                        child:
                        CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : const Icon(
                        Icons.cloud_upload_rounded,
                      ),
                      label: Text(
                        uploadingImage
                            ? 'Subiendo...'
                            : 'Subir evidencia',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Global.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius:
                          BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                IconButton.outlined(
                  onPressed: uploadingImage
                      ? null
                      : _clearSelection,
                  tooltip: 'Quitar selección',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSelectedFilePreview() {
    if (selectedImage == null &&
        selectedDocument == null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.cloud_upload_outlined,
            size: 42,
            color: Global.text.withOpacity(0.30),
          ),
          const SizedBox(height: 10),
          Text(
            'Ningún archivo seleccionado',
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: Global.text.withOpacity(0.60),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Seleccione una imagen o documento',
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: Global.text.withOpacity(0.42),
            ),
          ),
        ],
      );
    }

    if (selectedDocument != null) {
      return Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _documentIcon(
              selectedDocument!.extension,
            ),
            const SizedBox(height: 10),
            Text(
              selectedDocument!.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Global.text,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Documento seleccionado',
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: Global.text.withOpacity(0.50),
              ),
            ),
          ],
        ),
      );
    }

    return FutureBuilder(
      future: selectedImage!.readAsBytes(),
      builder: (context, snapshot) {
        if (snapshot.connectionState ==
            ConnectionState.waiting) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        if (!snapshot.hasData) {
          return const Center(
            child: Icon(
              Icons.image_not_supported_outlined,
            ),
          );
        }

        return InkWell(
          onTap: () {
            viewOneImageAsesorCliente(
              selectedImage!,
            );
          },
          child: Image.memory(
            snapshot.data!,
            width: double.infinity,
            height: double.infinity,
            fit: BoxFit.contain,
          ),
        );
      },
    );
  }

  bool _editorFacturaActivo() => mounted &&
      controller.page.value == AsesorRoutes.editConsumo;

  Future<void> _pegarImagen(XFile imagen) async {
    if (!_editorFacturaActivo()) return;
    if (facturaPendiente) {
      Get.snackbar('Factura pendiente', 'Desactiva Factura pendiente para adjuntar evidencia.');
      return;
    }
    if (loading || uploadingImage || analyzingWithAI) {
      Get.snackbar('Error', 'Espera a que termine la operacion actual.');
      return;
    }
    if (selectedImage != null || selectedDocument != null) {
      Get.snackbar('Error', 'Sube o quita primero el archivo seleccionado.');
      return;
    }
    setState(() {
      selectedImage = imagen;
      isDocumentSelected = false;
    });
    await _uploadSelectedEvidence(desdePegado: true);
  }

  Future<void> _uploadSelectedEvidence({bool desdePegado = false}) async {
    if (!_editorFacturaActivo() || loading || uploadingImage ||
        analyzingWithAI || facturaPendiente) return;
    final imagen = selectedImage;
    final documento = selectedDocument;
    if (imagen == null && documento == null) return;

    // Bloquear antes de crear un registro o iniciar una peticion, tambien
    // cuando el usuario pega otra imagen rapidamente o pulsa Guardar.
    final tipo = tipoSeleccionado ?? 'Agua';
    final creadoPor = controller.User['id_usuario'];
    setState(() => uploadingImage = true);
    try {
      var id = int.tryParse('${clientController.Consumo['id_consumo'] ?? ''}');
      if (id == null || id <= 0) {
        final nuevoId = await createConsumoApi(
          onRevision: _registroRevision.capture,
          tipo: tipo,
          idMipyme: clientController.Client['mipyme']['id_mipyme'],
          createdBy: creadoPor,
        );
        if (nuevoId <= 0) throw StateError('No se pudo registrar la factura.');
        if (!_editorFacturaActivo() || clientController.Consumo['id_consumo'] != null) return;
        // Conservar el identificador si una carga o un refresco posterior falla.
        id = nuevoId;
        clientController.setConsumo({
          ...clientController.Consumo,
          'id_consumo': id,
          'tipo': tipo,
        });
      }
      final idConsumo = id;
      bool sigueFactura() => _editorFacturaActivo() &&
          '${clientController.Consumo['id_consumo']}' == '$idConsumo';
      if (!sigueFactura()) return;
      if (imagen != null) {
        await uploadImagenConsumoApi(
          idConsumo: idConsumo,
          createdBy: creadoPor,
          image: imagen,
        );
      } else {
        await uploadDocumentoConsumoApi(
          idConsumo: idConsumo,
          createdBy: creadoPor,
          documento: documento!,
        );
      }
      if (!sigueFactura()) return;
      _clearSelection();
      final factura = await getConsumoApi(idConsumo: idConsumo);
      if (!sigueFactura()) return;
      clientController.setConsumo(factura);
      await clientController.refreshClient();
      if (!sigueFactura()) return;
      // Al pegar evidencia no descartar otros datos escritos en el formulario.
      if (!desdePegado) {
        controller.hasUnsavedChanges.value = eraPendiente && !facturaPendiente;
      }
      Get.snackbar('OK', imagen != null
          ? 'Imagen subida correctamente' : 'Documento subido correctamente');
    } catch (error) {
      if (!_editorFacturaActivo()) return;
      if (selectedImage != null || selectedDocument != null) {
        controller.hasUnsavedChanges.value = true;
      }
      Get.snackbar('Error', error.toString(), snackPosition: SnackPosition.BOTTOM);
    } finally {
      if (mounted) setState(() => uploadingImage = false);
    }
  }

  void _clearSelection() {
    setState(() {
      selectedImage = null;
      selectedDocument = null;
      isDocumentSelected = false;
    });
  }

  Widget _buildExistingFiles() {
    final files = List<Map<String, dynamic>>.from(
      clientController.Consumo["imagenes"] ?? [],
    );

    final images = files.where((file) {
      final extension = (file["extension"] ?? "")
          .toString()
          .toLowerCase();

      return [
        "jpg",
        "jpeg",
        "png",
        "gif",
        "webp",
      ].contains(extension);
    }).toList();

    final documents = files.where((file) {
      final extension = (file["extension"] ?? "")
          .toString()
          .toLowerCase();

      return [
        "pdf",
        "doc",
        "docx",
        "xls",
        "xlsx",
        "csv",
      ].contains(extension);
    }).toList();

    return _SectionCard(
      title: 'Archivos adjuntos',
      subtitle: '${files.length} archivos registrados',
      icon: Icons.folder_copy_outlined,
      color: const Color(0xFFF5A000),
      child: files.isEmpty
          ? Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          vertical: 28,
        ),
        child: Column(
          children: [
            Icon(
              Icons.folder_off_outlined,
              size: 34,
              color: Global.text.withOpacity(0.30),
            ),
            const SizedBox(height: 8),
            Text(
              'No hay archivos adjuntos',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Global.text.withOpacity(0.55),
              ),
            ),
          ],
        ),
      )
          : Column(
        crossAxisAlignment:
        CrossAxisAlignment.start,
        children: [
          if (images.isNotEmpty) ...[
            Text(
              'Imágenes',
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Global.text,
              ),
            ),
            const SizedBox(height: 10),

            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics:
                const BouncingScrollPhysics(),
                itemCount: images.length,
                separatorBuilder: (_, __) =>
                const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final image = images[index];

                  return InkWell(
                    onTap: () async {
                      await _openConsumptionGallery(
                        images,
                        index,
                      );
                    },
                    borderRadius:
                    BorderRadius.circular(11),
                    child: ClipRRect(
                      borderRadius:
                      BorderRadius.circular(11),
                      child: Image.network(
                        Utils.buildUrl(image),
                  headers: Utils.imageHeaders,
                        width: 104,
                        height: 104,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (_, error, stackTrace) {
                          return Container(
                            width: 104,
                            height: 104,
                            color: Global.bg,
                            child: Icon(
                              Icons
                                  .image_not_supported_outlined,
                              color: Global.text
                                  .withOpacity(0.35),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ],

          if (images.isNotEmpty &&
              documents.isNotEmpty)
            const SizedBox(height: 18),

          if (documents.isNotEmpty) ...[
            if (_abriendoDocumento)
              const LinearProgressIndicator(),
            Text(
              'Documentos',
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Global.text,
              ),
            ),
            const SizedBox(height: 8),

            ...documents.map((document) {
              final String extension =
              (document["extension"] ?? "")
                  .toString()
                  .toUpperCase();

              final String documentName =
                  document["nombre_original"]
                      ?.toString() ??
                      'Documento';

              final int? idArchivo = int.tryParse(
                document["id_archivo"]
                    ?.toString() ??
                    '',
              );

              final bool deleting =
                  idArchivo != null &&
                      deletingDocumentIds.contains(
                        idArchivo,
                      );

              return Padding(
                padding: const EdgeInsets.only(
                  bottom: 8,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: Global.bg.withOpacity(0.55),
                    borderRadius:
                    BorderRadius.circular(12),
                    border: Border.all(
                      color: deleting
                          ? Colors.red.withOpacity(0.30)
                          : Global.text.withOpacity(0.07),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Zona que abre el documento.
                      Expanded(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: deleting || _abriendoDocumento
                                ? null
                                : () async {
                              try {
                                await openDocumento(
                                  document,
                                );
                              } catch (error) {
                                Get.snackbar(
                                  'No fue posible abrirlo',
                                  error.toString(),
                                  snackPosition:
                                  SnackPosition.BOTTOM,
                                );
                              }
                            },
                            borderRadius:
                            const BorderRadius.horizontal(
                              left: Radius.circular(12),
                            ),
                            child: Padding(
                              padding:
                              const EdgeInsets.all(11),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    alignment:
                                    Alignment.center,
                                    decoration:
                                    BoxDecoration(
                                      color: Global.container,
                                      borderRadius:
                                      BorderRadius.circular(
                                        10,
                                      ),
                                    ),
                                    child: _documentIcon(
                                      document["extension"],
                                    ),
                                  ),

                                  const SizedBox(width: 11),

                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment
                                          .start,
                                      children: [
                                        Text(
                                          documentName,
                                          maxLines: 1,
                                          overflow:
                                          TextOverflow
                                              .ellipsis,
                                          style:
                                          GoogleFonts.poppins(
                                            fontSize: 12.5,
                                            fontWeight:
                                            FontWeight.w500,
                                            color: Global.text,
                                          ),
                                        ),

                                        const SizedBox(
                                          height: 2,
                                        ),

                                        Text(
                                          extension.isEmpty
                                              ? 'Documento'
                                              : extension,
                                          style:
                                          GoogleFonts.poppins(
                                            fontSize: 10.5,
                                            color: Global
                                                .textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),

                                  Icon(
                                    Icons.open_in_new_rounded,
                                    size: 18,
                                    color: Global.textSecondary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),

                      Container(
                        width: 1,
                        height: 42,
                        color:
                        Global.text.withOpacity(0.08),
                      ),

                      // Acción independiente para eliminar.
                      Padding(
                        padding:
                        const EdgeInsets.symmetric(
                          horizontal: 6,
                        ),
                        child: IconButton(
                          onPressed:
                          deleting || idArchivo == null
                              ? null
                              : () {
                            _confirmDeleteDocument(
                              document,
                            );
                          },
                          tooltip: deleting
                              ? 'Eliminando...'
                              : 'Eliminar documento',
                          icon: deleting
                              ? const SizedBox(
                            width: 19,
                            height: 19,
                            child:
                            CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.red,
                            ),
                          )
                              : const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.red,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildDangerZone() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.045),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.red.withOpacity(0.22),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.red,
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment:
              CrossAxisAlignment.start,
              children: [
                Text(
                  'Eliminar factura',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.red,
                  ),
                ),
                Text(
                  'Esta acción requiere confirmación.',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Global.text.withOpacity(0.55),
                  ),
                ),
              ],
            ),
          ),

          OutlinedButton(
            onPressed: uploadingImage ? null : confirmDeleteConsumo,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: BorderSide(
                color: Colors.red.withOpacity(0.45),
              ),
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }

  Widget _buildInvoiceFields(bool isDesktop) {
    return Column(
      children: [
        _responsiveFields(
          isDesktop: isDesktop,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tipo de consumo',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Global.text,
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: tipoSeleccionado,
                  items: tipos.map((tipo) {
                    return DropdownMenuItem<String>(
                      value: tipo,
                      child: Text(tipo),
                    );
                  }).toList(),
                  onChanged: eraPendiente ? null : (value) {
                    setState(() {
                      tipoSeleccionado = value;
                      if(!servicioVerde) facturaPendiente = false;
                    });

                    _markAsChanged();
                  },
                  decoration: Wapp.TextFieldDecoration(
                    Global.primary,
                    true,
                    'Tipo de consumo',
                    Icons.category_outlined,
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Seleccione un tipo de consumo';
                    }

                    return null;
                  },
                ),
              ],
            ),

            if(!facturaPendiente) _input(proveedorCtrl, 'Proveedor', Icons.business_outlined),
          ],
        ),

        if(facturaPendiente) ...[
          _inputMoney(declaradoCtrl, 'Valor mensual aproximado (COP)', Icons.attach_money_rounded, 'Valor declarado'),
          const SizedBox(height: 12),
          _inputArea(observacionesCtrl, 'Observaciones', Icons.description_outlined, 'Observaciones'),
        ] else ...[
        const SizedBox(height: 14),

        _responsiveFields(
          isDesktop: isDesktop,
          children: [
            _inputMoney(
              valorCtrl,
              'Valor factura',
              Icons.attach_money_rounded,
              'Valor de la factura',
            ),

            _input(
              unidadCtrl,
              'Unidad (kWh, m³)',
              Icons.straighten_rounded,
            ),
          ],
        ),
        const SizedBox(height: 14),
        _inputNumber(tarifaCtrl, 'Tarifa unitaria (COP por unidad)', Icons.price_change_outlined,
          keyboardType: const TextInputType.numberWithOptions(decimal:true)),
        if(servicioVerde) ...[
          const SizedBox(height: 14),
          _buildPorcentajePago(),
        ],
        if(eraPendiente && declaradoCtrl.text.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top:10), child: Text('Valor mensual declarado anteriormente: ${declaradoCtrl.text} COP')),
        ],
      ],
    );
  }

  void _seleccionarPorcentaje(double porcentaje) {
    if (!porcentaje.isFinite || porcentaje < 0 || porcentaje > 100) return;
    porcentajePagoCtrl.text = porcentaje == porcentaje.roundToDouble()
        ? porcentaje.toInt().toString() : porcentaje.toString();
  }

  Widget _buildPorcentajePago() {
    final registrado = _decimal(porcentajePagoCtrl.text);
    final valido = registrado != null && registrado.isFinite &&
        registrado >= 0 && registrado <= 100;
    final porcentaje = valido ? registrado! : 100.0;
    final valorFactura = _parseCop(valorCtrl.text);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Global.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Global.primary.withOpacity(0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.percent_rounded, color: Global.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(child: Text('Porcentaje de la factura que paga el negocio',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13))),
              const SizedBox(width: 8),
              Text(valido ? '${_cop(porcentaje)} %' : 'Sin definir',
                style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700,
                  color: Global.primary)),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final opcion in [25.0, 50.0, 75.0, 100.0])
                ChoiceChip(
                  label: Text(opcion == 100 ? 'Pago total · 100 %' : '${opcion.toInt()} %'),
                  selected: valido && porcentaje == opcion,
                  onSelected: (_) => _seleccionarPorcentaje(opcion),
                  selectedColor: Global.primary.withOpacity(0.18),
                  checkmarkColor: Global.primary,
                ),
              SizedBox(
                width: 170,
                child: TextFormField(
                  controller: porcentajePagoCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: 'Otro porcentaje',
                    suffixText: '%',
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  inputFormatters: [
                    TextInputFormatter.withFunction((oldValue, newValue) {
                      final texto = newValue.text;
                      if (texto.isEmpty) return newValue;
                      if (!RegExp(r'^\d{1,3}(?:[.,]\d*)?$').hasMatch(texto)) return oldValue;
                      final n = _decimal(texto);
                      return n != null && n.isFinite && n >= 0 && n <= 100
                          ? newValue : oldValue;
                    }),
                  ],
                  validator: (texto) {
                    final n = _decimal(texto ?? '');
                    return n == null || !n.isFinite || n < 0 || n > 100
                        ? 'Ingrese de 0 a 100' : null;
                  },
                ),
              ),
            ],
          ),
          if (!valido)
            const Padding(padding: EdgeInsets.only(top: 8),
              child: Text('Ingrese un porcentaje entre 0 y 100 antes de guardar.')),
          if (valido && valorFactura != null && valorFactura.isFinite) ...[
            const SizedBox(height: 12),
            Text('Valor asumido por el negocio: ${_cop(valorFactura * porcentaje / 100)} COP',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ],
      ),
    );
  }

  Widget _evidenceSourceButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(
        icon,
        size: 18,
      ),
      label: Text(
        label,
        style: GoogleFonts.poppins(
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: Global.primary,
        disabledForegroundColor:
        Global.text.withOpacity(0.30),
        side: BorderSide(
          color: onPressed == null
              ? Global.text.withOpacity(0.10)
              : Global.primary.withOpacity(0.35),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteDocument(Map<String, dynamic> document,) async {
    final int? idArchivo = int.tryParse(
      document["id_archivo"]?.toString() ?? '',
    );

    if (idArchivo == null) {
      Get.snackbar(
        'Información incompleta',
        'El documento no contiene un id_archivo válido.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
      return;
    }

    final String documentName =
        document["nombre_original"]?.toString() ??
            'Documento';

    final bool confirmed =
        await Get.dialog<bool>(
          AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Eliminar documento',
                  ),
                ),
              ],
            ),
            content: Text(
              '¿Deseas eliminar “$documentName”?\n\n'
                  'Esta acción no se puede deshacer.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Get.back(result: false);
                },
                child: const Text('Cancelar'),
              ),
              FilledButton.icon(
                onPressed: () {
                  Get.back(result: true);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                ),
                label: const Text('Eliminar'),
              ),
            ],
          ),
        ) ??
            false;

    if (!confirmed || !mounted) {
      return;
    }

    final dynamic idConsumo =
    clientController.Consumo["id_consumo"];

    if (idConsumo == null) {
      Get.snackbar(
        'Información incompleta',
        'No se encontró el consumo relacionado.',
        snackPosition: SnackPosition.BOTTOM,
      );
      return;
    }

    setState(() {
      deletingDocumentIds.add(idArchivo);
    });

    try {
      await deleteImagenConsumoApi(
        idArchivo: idArchivo,
      );

      final updatedConsumption =
      await getConsumoApi(
        idConsumo: idConsumo,
      );

      clientController.setConsumo(
        updatedConsumption,
      );

      if (!mounted) {
        return;
      }

      setState(() {});

      Get.snackbar(
        'Documento eliminado',
        'El documento fue eliminado correctamente.',
        snackPosition: SnackPosition.BOTTOM,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }

      Get.snackbar(
        'No fue posible eliminar',
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red,
        colorText: Colors.white,
        duration: const Duration(seconds: 5),
      );
    } finally {
      if (mounted) {
        setState(() {
          deletingDocumentIds.remove(idArchivo);
        });
      }
    }
  }
}

class _PremiumHeader extends StatelessWidget {
  final String title;
  final bool hasUnsavedChanges;
  final bool loading;
  final VoidCallback onBack;
  final VoidCallback? onSave;

  const _PremiumHeader({
    required this.title,
    required this.hasUnsavedChanges,
    required this.loading,
    required this.onBack,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDesktop =
        MediaQuery.sizeOf(context).width >= 800;

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
      ),
      color: Global.bg,
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            tooltip: 'Volver',
            icon: const Icon(
              Icons.arrow_back_rounded,
            ),
          ),

          const SizedBox(width: 4),

          Expanded(
            child: Column(
              mainAxisAlignment:
              MainAxisAlignment.center,
              crossAxisAlignment:
              CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: isDesktop ? 20 : 17,
                    fontWeight: FontWeight.w600,
                    color: Global.text,
                  ),
                ),
                if (hasUnsavedChanges)
                  Text(
                    'Cambios sin guardar',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: Colors.orange,
                    ),
                  ),
              ],
            ),
          ),

          SizedBox(
            height: 42,
            child: ElevatedButton.icon(
              onPressed: onSave,
              icon: loading
                  ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(
                Icons.save_outlined,
                size: 19,
              ),
              label: isDesktop
                  ? Text(
                loading
                    ? 'Guardando...'
                    : 'Guardar',
              )
                  : const SizedBox.shrink(),
              style: ElevatedButton.styleFrom(
                backgroundColor: Global.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius:
                  BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Global.container,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Global.text.withOpacity(0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.045),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment:
        CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius:
                  BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                  CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.poppins(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Global.text,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: Global.text
                            .withOpacity(0.55),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    );
  }
}


/// Presentación del historial; no modifica los consumos ni sus períodos.
class _GraficoHistorialFactura extends StatefulWidget {
  final List<MapEntry<String, double>> puntos;
  final bool tieneActual;
  final double? promedio;
  final String unidad;
  final String Function(num) formato;

  const _GraficoHistorialFactura({
    required this.puntos,
    required this.tieneActual,
    required this.promedio,
    required this.unidad,
    required this.formato,
  });

  @override
  State<_GraficoHistorialFactura> createState() => _GraficoHistorialFacturaState();
}

class _GraficoHistorialFacturaState extends State<_GraficoHistorialFactura> {
  final _scroll = ScrollController(keepScrollOffset: false);
  static const double _altoPlot = 144;
  static const double _altoBarras = 106;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _desplazar(int sentido, double anchoBarra) {
    if (!_scroll.hasClients) return;
    final posicion = _scroll.position;
    final paso = (posicion.viewportDimension / anchoBarra).floor();
    final destino = (posicion.pixels + sentido * (paso > 1 ? paso - 1 : 1) * anchoBarra)
        .clamp(posicion.minScrollExtent, posicion.maxScrollExtent).toDouble();
    _scroll.animateTo(destino,
      duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
  }

  Widget _flecha({required bool visible, required int sentido, required double anchoBarra}) {
    // Se conserva el espacio para que las flechas no desplacen la leyenda.
    return SizedBox(width: 40, height: 40, child: visible
        ? IconButton(
            tooltip: sentido < 0 ? 'Ver meses anteriores' : 'Ver meses siguientes',
            style: IconButton.styleFrom(
              backgroundColor: Global.primary.withOpacity(.12),
              foregroundColor: Global.primary,
              padding: EdgeInsets.zero,
            ),
            icon: Icon(sentido < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, size: 26),
            onPressed: () => _desplazar(sentido, anchoBarra),
          )
        : const SizedBox.shrink());
  }

  @override
  Widget build(BuildContext context) {
    final puntos = widget.puntos;
    final promedio = widget.promedio;
    final colorPromedio = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFFFC46B) : const Color(0xFFA05C14);
    final maximo = puntos.fold<double>(
      promedio != null && promedio > 1 ? promedio : 1.0,
      (m, p) => p.value > m ? p.value : m,
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: Global.text.withOpacity(.12)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Historial de consumo ${widget.unidad}',
          style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, constraints) {
          final ancho = (constraints.maxWidth / puntos.length).clamp(76.0, 125.0).toDouble();
          final anchoGrafico = ancho * puntos.length;
          final desborda = anchoGrafico > constraints.maxWidth + .5;
          final maxDesplazamiento = desborda ? anchoGrafico - constraints.maxWidth : 0.0;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (promedio != null || desborda)
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(child: promedio == null ? const SizedBox.shrink() : Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6, runSpacing: 3,
                  children: [
                    SizedBox(width: 25, height: 12,
                      child: CustomPaint(painter: _LineaPromedioFactura(colorPromedio))),
                    Text('Promedio: ${widget.formato(promedio)} ${widget.unidad}',
                      style: TextStyle(color: colorPromedio, fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                )),
                if (desborda)
                  AnimatedBuilder(animation: _scroll, builder: (context, _) {
                    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
                    return Row(mainAxisSize: MainAxisSize.min, children: [
                      _flecha(visible: offset > .5, sentido: -1, anchoBarra: ancho),
                      const SizedBox(width: 4),
                      _flecha(visible: offset < maxDesplazamiento - .5, sentido: 1, anchoBarra: ancho),
                    ]);
                  }),
              ]),
            const SizedBox(height: 6),
            NotificationListener<ScrollMetricsNotification>(
              onNotification: (_) {
                // Al cambiar el ancho o el número de barras, refrescar los límites
                // después del layout; evita mostrar una flecha sin recorrido.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() {});
                });
                return false;
              },
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                child: SizedBox(width: anchoGrafico, child: Column(children: [
                  SizedBox(height: _altoPlot, child: Stack(children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (var i = 0; i < puntos.length; i++)
                        SizedBox(width: ancho, height: _altoPlot, child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            width: 28,
                            height: _altoBarras * puntos[i].value / maximo,
                            decoration: BoxDecoration(
                              color: Global.primary.withOpacity(widget.tieneActual && i == puntos.length - 1 ? 1.0 : .42),
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ),
                        )),
                    ]),
                    if (promedio != null)
                      Positioned(left: 0, right: 0,
                        top: _altoPlot - _altoBarras * promedio / maximo - 2,
                        height: 2,
                        child: IgnorePointer(child: CustomPaint(painter: _LineaPromedioFactura(colorPromedio))),
                      ),
                    for (var i = 0; i < puntos.length; i++)
                      Positioned(left: i * ancho, width: ancho,
                        top: _altoPlot - _altoBarras * puntos[i].value / maximo - 20,
                        child: Center(child: Container(
                          color: Global.container,
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Text(widget.formato(puntos[i].value),
                            maxLines: 1, style: const TextStyle(fontSize: 11)),
                        )),
                      ),
                  ])),
                  Container(height: 1, color: Global.text.withOpacity(.2)),
                  const SizedBox(height: 6),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final punto in puntos)
                      SizedBox(width: ancho, child: Text(punto.key,
                        textAlign: TextAlign.center, style: const TextStyle(fontSize: 11))),
                  ]),
                ])),
              ),
            ),
          ]);
        }),
      ]),
    );
  }
}

class _LineaPromedioFactura extends CustomPainter {
  final Color color;
  const _LineaPromedioFactura(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()..color = color..strokeWidth = 1.5;
    for (double x = 0; x < size.width; x += 9) {
      final fin = (x + 5).clamp(0.0, size.width).toDouble();
      canvas.drawLine(Offset(x, size.height / 2), Offset(fin, size.height / 2), trazo);
    }
  }

  @override
  bool shouldRepaint(covariant _LineaPromedioFactura oldDelegate) => oldDelegate.color != color;
}
