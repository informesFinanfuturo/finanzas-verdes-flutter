import 'dart:ui';

import 'package:finanzas_verdes/main.dart';
import 'package:flutter/material.dart';

class Global {
  static Color get bg => controller.isDark.value ? Color(0xFF232323) : Color(0xFFF2F3F4);
  static Color get primary => controller.isDark.value ? Color(0xFFa9d42d) : Color(0xFF30664a);
  //static Color get primary => controller.isDark.value ? Color(0xFF30664a) : Color(0xFFa9d42d);
  static Color get secondary => controller.isDark.value ? Color(0xFF8a0079) : Color(0xFF8a0079);
  static Color get contrast => controller.isDark.value ? Color(0xFFa9d42d) : Color(0xFFa9d42d);
  static Color get text => controller.isDark.value ? Colors.white : Colors.black;
  static Color get textSecondary => controller.isDark.value ? Colors.white.withOpacity(0.6) : Colors.black.withOpacity(0.6);
  static Color get absolute => controller.isDark.value ? Colors.black : Colors.white;
  static Color get container => controller.isDark.value ? primary.withOpacity(0.1) : Colors.white.withOpacity(0.8);

  // Superficie opaca de modales: conserva el tono sin mostrar el fondo.
  static Color get modalBackground => Color.alphaBlend(container, bg);

  // API

  static String get baseUrl {
    const url = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: '',
    );

    if (url.isEmpty) {
      throw StateError(
        'La dirección de la API no está configurada.',
      );
    }

    return url.endsWith('/') ? url : '$url/';
  }

  //static String baseUrl = "http://localhost:3000/api/";

  static List<Map<String, dynamic>> itemConfig = [

    // ELECTRODOMÉSTICO GENERAL
    {
      "tipo_item": "Electrodoméstico",
      "tiposProveedorPermitidos": ["Electrodomésticos"],

      "campos": [
        {
          "key": "marca",
          "label": "Marca",
          "type": "text",
          "required": true
        },
        {
          "key": "voltaje",
          "label": "Voltaje",
          "type": "number",
          "required": true
        },
        {
          "key": "garantia",
          "label": "Meses de garantía",
          "type": "text"
        }
      ]
    },

    {
      "tipo_item": "Nevera",
      "tiposProveedorPermitidos": ["Electrodomésticos"],

      "campos": [
        {"key": "marca", "label": "Marca", "type": "text"},
        {"key": "modelo", "label": "Modelo", "type": "text"},
        {"key": "tipo_refrigeracion", "label": "Tipo de refrigeración", "type": "select", "options": ["Doméstica", "Comercial cerrada", "Comercial abierta"]},
        {"key": "clase_retiq", "label": "Clase RETIQ", "type": "text"},
        {"key": "reglamento_retiq", "label": "Reglamento de la etiqueta RETIQ", "type": "text"},
        {"key": "fuente_ficha_tecnica", "label": "Fuente de la ficha técnica", "type": "text"},
        {"key": "consumo_kwh_mes", "label": "Consumo (kWh/mes)", "type": "number"},
        {"key": "ahorro_relativo_pct", "label": "Ahorro relativo (%)", "type": "number"},
        {"key": "ier_pct", "label": "IER (%)", "type": "number"},
        {
          "key": "capacidad",
          "label": "Capacidad (Litros)",
          "type": "number",
          "required": true
        },
        {
          "key": "nivel_refrigerante",
          "label": "Nivel de refrigerante",
          "type": "number"
        },
        {
          "key": "consumo",
          "label": "Consumo energético",
          "type": "text"
        }
      ]
    },

    {
      "tipo_item": "Horno",
      "tiposProveedorPermitidos": ["Electrodomésticos", "Cocina Industrial"],

      "campos": [
        {"key": "clase_retiq", "label": "Clase RETIQ", "type": "text"},
        {"key": "reglamento_retiq", "label": "Reglamento de la etiqueta RETIQ", "type": "text"},
        {"key": "fuente_ficha_tecnica", "label": "Fuente de la ficha técnica", "type": "text"},
        {"key": "indice_eficiencia_cavidad", "label": "Índice de eficiencia de cavidad", "type": "number"},
        {"key": "sin_etiqueta", "label": "¿Fuera del etiquetado RETIQ?", "type": "select", "options": ["Sí", "No"]},
        {"key": "energia", "label": "Fuente de energía", "type": "select", "options": ["Electricidad", "Gas natural", "GLP", "Otra"]},
        {"key": "consumo_kwh_mes", "label": "Consumo (kWh/mes)", "type": "number"},
        {"key": "consumo_kwh_hora", "label": "Consumo (kWh por hora de uso)", "type": "number"},
        {
          "key": "tipo_horno",
          "label": "Tipo de horno",
          "type": "select",
          "options": ["Eléctrico", "Gas", "Industrial", "Convencional", "Convección"],
          "required": true
        },
        {
          "key": "capacidad_litros",
          "label": "Capacidad (Litros)",
          "type": "number",
          "required": true
        },
        {
          "key": "potencia",
          "label": "Potencia (W)",
          "type": "number"
        },
        {
          "key": "voltaje",
          "label": "Voltaje",
          "type": "select",
          "options": ["110V", "220V", "Mixto"]
        },
        {
          "key": "temperatura_max",
          "label": "Temperatura máxima (°C)",
          "type": "number"
        },
        {
          "key": "numero_parrillas",
          "label": "Número de parrillas",
          "type": "number"
        },
        {
          "key": "consumo_gas",
          "label": "Consumo de gas",
          "type": "text"
        },
        {
          "key": "eficiencia_energetica",
          "label": "Eficiencia energética",
          "type": "select",
          "options": ["A", "B", "C", "D", "E"]
        },
        {
          "key": "estado",
          "label": "Estado",
          "type": "select",
          "options": ["Nuevo", "Usado", "Reacondicionado"],
          "required": true
        }
      ]
    },

    {
      "tipo_item": "Aire acondicionado",
      "tiposProveedorPermitidos": [
        "Electrodomésticos"
      ],
      "campos": [
        {"key": "subtipo_equipo", "label": "Tipo de aire acondicionado", "type": "select", "options": ["Minisplit", "Multisplit", "VRF", "Portátil", "Otro"]},
        {"key": "consumo_kwh_mes", "label": "Consumo (kWh/mes)", "type": "number"},
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "capacidad_btu_h",
          "label": "Capacidad (BTU/h)",
          "type": "number"
        },
        {
          "key": "cspf",
          "label": "CSPF",
          "type": "number"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Luminaria",
      "tiposProveedorPermitidos": [
        "Electrodomésticos"
      ],
      "campos": [
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Lavadora",
      "tiposProveedorPermitidos": [
        "Electrodomésticos"
      ],
      "campos": [
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "capacidad_kg",
          "label": "Capacidad (kg)",
          "type": "number"
        },
        {
          "key": "consumo_kwh_ciclo",
          "label": "Consumo (kWh/ciclo)",
          "type": "number"
        },
        {
          "key": "factor_energia",
          "label": "Factor de energía (L/kWh/ciclo)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Secadora",
      "tiposProveedorPermitidos": [
        "Electrodomésticos"
      ],
      "campos": [
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "capacidad_kg",
          "label": "Capacidad (kg)",
          "type": "number"
        },
        {
          "key": "consumo_kwh_ciclo",
          "label": "Consumo (kWh/ciclo)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Calentador de agua",
      "tiposProveedorPermitidos": [
        "Electrodomésticos"
      ],
      "campos": [
        {"key": "consumo_kwh_dia", "label": "Consumo (kWh/día, ficha técnica)", "type": "number"},
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "capacidad_l",
          "label": "Capacidad (L)",
          "type": "number"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Televisor",
      "tiposProveedorPermitidos": [
        "Electrodomésticos"
      ],
      "campos": [
        {"key": "consumo_kwh_mes", "label": "Consumo (kWh/mes)", "type": "number"},
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "tamano_pulgadas",
          "label": "Tamaño (pulgadas)",
          "type": "number"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Microondas",
      "tiposProveedorPermitidos": [
        "Electrodomésticos",
        "Cocina Industrial"
      ],
      "campos": [
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Vitrina caliente",
      "tiposProveedorPermitidos": [
        "Cocina Industrial"
      ],
      "campos": [
        {"key": "termostato", "label": "¿Tiene termostato?", "type": "select", "options": ["Sí", "No"]},
        {"key": "vidrio_doble", "label": "¿Tiene vidrio doble?", "type": "select", "options": ["Sí", "No"]},
        {"key": "aislamiento", "label": "¿Tiene aislamiento?", "type": "select", "options": ["Sí", "No"]},
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Extractor",
      "tiposProveedorPermitidos": [
        "Electrodomésticos",
        "Cocina Industrial"
      ],
      "campos": [
        {"key": "tecnologia_motor", "label": "Tecnología del motor", "type": "select", "options": ["DC sin escobillas", "EC", "Inverter", "Motor convencional", "Otra"]},
        {"key": "tipo_motor", "label": "Tipo de alimentación del motor", "type": "select", "options": ["Monofásico", "Trifásico", "Otro"]},
        {"key": "cumple_retiq_motor_2026", "label": "¿Cumple mínimo de eficiencia RETIQ 2026?", "type": "select", "options": ["Sí", "No"]},
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        },
        {
          "key": "caudal_aire_m3_h",
          "label": "Caudal de aire (m³/h)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Ventilador",
      "tiposProveedorPermitidos": [
        "Electrodomésticos"
      ],
      "campos": [
        {"key": "tecnologia_motor", "label": "Tecnología del motor", "type": "select", "options": ["DC sin escobillas", "EC", "Inverter", "Motor convencional", "Otra"]},
        {"key": "tipo_motor", "label": "Tipo de alimentación del motor", "type": "select", "options": ["Monofásico", "Trifásico", "Otro"]},
        {"key": "cumple_retiq_motor_2026", "label": "¿Cumple mínimo de eficiencia RETIQ 2026?", "type": "select", "options": ["Sí", "No"]},
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        },
        {
          "key": "caudal_aire_m3_h",
          "label": "Caudal de aire (m³/h)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Batidora",
      "tiposProveedorPermitidos": [
        "Cocina Industrial",
        "Electrodomésticos"
      ],
      "campos": [
        {"key": "tecnologia_motor", "label": "Tecnología del motor", "type": "select", "options": ["DC sin escobillas", "EC", "Inverter", "Motor convencional", "Otra"]},
        {"key": "tipo_motor", "label": "Tipo de alimentación del motor", "type": "select", "options": ["Monofásico", "Trifásico", "Otro"]},
        {"key": "cumple_retiq_motor_2026", "label": "¿Cumple mínimo de eficiencia RETIQ 2026?", "type": "select", "options": ["Sí", "No"]},
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        },
        {
          "key": "capacidad_l",
          "label": "Capacidad (L)",
          "type": "number"
        },
        {
          "key": "capacidad_kg",
          "label": "Capacidad (kg)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Molino",
      "tiposProveedorPermitidos": [
        "Cocina Industrial",
        "Electrodomésticos"
      ],
      "campos": [
        {"key": "tecnologia_motor", "label": "Tecnología del motor", "type": "select", "options": ["DC sin escobillas", "EC", "Inverter", "Motor convencional", "Otra"]},
        {"key": "tipo_motor", "label": "Tipo de alimentación del motor", "type": "select", "options": ["Monofásico", "Trifásico", "Otro"]},
        {"key": "cumple_retiq_motor_2026", "label": "¿Cumple mínimo de eficiencia RETIQ 2026?", "type": "select", "options": ["Sí", "No"]},
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "potencia_w",
          "label": "Potencia (W)",
          "type": "number"
        },
        {
          "key": "capacidad_kg",
          "label": "Capacidad (kg)",
          "type": "number"
        }
      ]
    },
    {
      "tipo_item": "Lavavajillas industrial",
      "tiposProveedorPermitidos": [
        "Cocina Industrial"
      ],
      "campos": [
        {
          "key": "marca",
          "label": "Marca",
          "type": "text"
        },
        {
          "key": "modelo",
          "label": "Modelo",
          "type": "text"
        },
        {
          "key": "tecnologia",
          "label": "Tecnología",
          "type": "text"
        },
        {
          "key": "clase_retiq",
          "label": "Clase RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "reglamento_retiq",
          "label": "Reglamento RETIQ, si aplica",
          "type": "text"
        },
        {
          "key": "fuente_ficha_tecnica",
          "label": "Fuente de la ficha técnica",
          "type": "text"
        },
        {
          "key": "consumo_l_ciclo",
          "label": "Consumo (L/ciclo)",
          "type": "number"
        },
        {
          "key": "consumo_kwh_ciclo",
          "label": "Consumo (kWh/ciclo)",
          "type": "number"
        }
      ]
    },

    // SERVICIO GENERAL
    {
      "tipo_item": "Servicio",
      "tiposProveedorPermitidos": ["Servicios"],

      "campos": [
        {
          "key": "duracion",
          "label": "Duración",
          "type": "text",
          "required": true
        },
        {
          "key": "modalidad",
          "label": "Modalidad",
          "type": "select",
          "options": ["Virtual", "Presencial", "Mixto"]
        }
      ]
    },

    // INSTALACIÓN
    {
      "tipo_item": "Instalación",
      "tiposProveedorPermitidos": ["Servicios"],

      "campos": [
        {
          "key": "tiempo_instalacion",
          "label": "Tiempo estimado",
          "type": "text"
        },
        {
          "key": "requiere_materiales",
          "label": "Requiere materiales",
          "type": "bool"
        }
      ]
    }

  ];

  static Map<String, Map<String, List<String>>> ubicaciones = {
    "Caldas": {
      "Manizales": [
        "Neira", "San José", "Centro",
        "El Cable", "San Jorge", "Otro"
      ],
      "Chinchiná": ["Marsella", "Palestina", "Otro"],
      "La Dorada": [
        "Caparrapí", "Guaduas", "Manzanares", "Marquetalia",
        "Norcasia", "Pensilvania", "Puerto Boyacá",
        "Puerto Salgar", "Puerto Triunfo", "Samaná",
        "Victoria", "Otro"
      ],
      "Riosucio": [
        "Anserma", "Belalcázar", "Belén de Umbría",
        "Guática", "Mistrató", "Quinchía",
        "Riosucio", "Risaralda", "Viterbo", "Otro"
      ],
      "Salamina": ["Aguadas", "Aranzazu", "Marulanda", "Pácora", "Otro"],
      "Supía": ["Caramanta", "Filadelfia", "La Merced", "Marmato", "Otro"],
      "Villamaría": ["Villamaría", "Otro"],
    },

    "Valle del Cauca": {
      "Buga": ["Tuluá", "Otro"]
    },

    "Cauca": {
      "Santander de Quilichao": ["Santander de Quilichao", "Otro"]
    },

    "Risaralda": {
      "Santa Rosa": ["Cartago", "Dosquebradas", "Pereira", "Obando", "Otro"]
    }
  };

  static List<String> tiposEmpresa = [
    "Restaurante",
    "Hotel",
    "Cafetería",
  ];

  static const List<String> tiposActivo = [
    "Neveras y refrigeración",
    "Aires acondicionados",
    "Luminarias",
    "Hornos eléctricos",
    "Lavadoras",
    "Secadoras",
    "Calentadores de agua",
    "Televisores",
    "Microondas y vitrinas calientes",
    "Extractores",
    "Ventiladores",
    "Batidoras y molinos",
    "Sanitarios",
    "Grifería",
    "Reductores de caudal",
    "Lavavajillas industrial"
];

  // Los alias se muestran con el nombre oficial sin reescribir inventarios historicos.
  static String _normalizarTipoActivo(dynamic value) => (value ?? '').toString().trim().toLowerCase()
      .replaceAll('á','a').replaceAll('é','e').replaceAll('í','i').replaceAll('ó','o').replaceAll('ú','u');
  static String? categoriaActivo(dynamic tipo, dynamic nombre) {
    final t = _normalizarTipoActivo(tipo), n = _normalizarTipoActivo(nombre);
    if (['neveras','refrigeracion','neveras y refrigeracion'].contains(t)) return 'Neveras y refrigeración';
    if (['hornos','hornos electricos'].contains(t)) {
      if (n.contains('microondas')) return 'Microondas y vitrinas calientes';
      if (RegExp(r'\bgas\b|\bglp\b').hasMatch(n)) return null;
      return 'Hornos eléctricos';
    }
    if (['iluminacion','luminarias'].contains(t)) return 'Luminarias';
    if (['grifos','griferia'].contains(t)) return RegExp('reductor|aireador').hasMatch(n) ? 'Reductores de caudal' : 'Grifería';
    if (['reductores de caudal','reductores'].contains(t)) return 'Reductores de caudal';
    if (['lava vajillas','lavavajillas','lavavajillas industrial'].contains(t)) return 'Lavavajillas industrial';
    if (['microondas','vitrinas calientes','microondas y vitrinas calientes'].contains(t)) return 'Microondas y vitrinas calientes';
    if (t == 'climatizacion') {
      if (n.contains('extractor')) return 'Extractores';
      if (n.contains('ventilador')) return 'Ventiladores';
      return RegExp(r'\baire\b|acondicionad|minisplit|mini.?split|\bsplit\b|\bvrf\b').hasMatch(n) ? 'Aires acondicionados' : null;
    }
    if (t == 'vitrinas') {
      if (RegExp(r'refriger|enfriad|congelad|\bfria\b').hasMatch(n)) return 'Neveras y refrigeración';
      if (RegExp('caliente|termic|calentad').hasMatch(n)) return 'Microondas y vitrinas calientes';
      return null;
    }
    if (t == 'batidoras y molinos' && n.contains('licuadora')) return null;
    for (final oficial in tiposActivo) {
      if (_normalizarTipoActivo(oficial) == t) return oficial;
    }
    return null;
  }
  static String etiquetaTipoActivo(dynamic tipo, dynamic nombre) =>
      categoriaActivo(tipo, nombre) ?? 'Fuera del piloto';
  // El valor historico se conserva al editar otros datos. No es una categoria nueva.
  static List<String> opcionesEdicionActivo(String? tipo, String nombre) {
    final opciones = List<String>.from(tiposActivo);
    if (tipo == null || tipo.trim().isEmpty || opciones.contains(tipo)) return opciones;
    final oficial = categoriaActivo(tipo,nombre);
    if (oficial != null) opciones.remove(oficial);
    return [tipo,...opciones];
  }

}
