
SELECT*FROM "DetallePedido"

SELECT*FROM "Pedidos"

SELECT * FROM "Proveedores"

WHERE table_name = 'Productos';


CREATE OR REPLACE PROCEDURE insertar_proveedor(
    p_direccion VARCHAR,
    p_tipo_proveedor VARCHAR,
    p_telefono VARCHAR,
    -- Campos EMPRESA
    p_razonSocial VARCHAR DEFAULT NULL,
    p_rfc VARCHAR DEFAULT NULL,
    -- Campos INDEPENDIENTE
    p_nombre VARCHAR DEFAULT NULL,
    p_apellidoPaterno VARCHAR DEFAULT NULL,
    p_apellidoMaterno VARCHAR DEFAULT NULL,
    p_tipoServicio VARCHAR DEFAULT NULL,
    p_estado BOOLEAN DEFAULT TRUE,
    INOUT p_nueva_clave VARCHAR DEFAULT NULL 
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. VALIDACIONES GENERALES
    IF NULLIF(TRIM(p_direccion), '') IS NULL THEN
        RAISE EXCEPTION 'La DIRECCIÓN es obligatoria';
    END IF;

    IF p_telefono IS NULL OR TRIM(p_telefono) !~ '^[0-9]{10}$' THEN
        RAISE EXCEPTION 'El TELÉFONO debe tener 10 dígitos numéricos';
    END IF;

    -- Generar la clave
    p_nueva_clave := generar_clave_proveedor();

    -- 2. INSERTAR EN TABLA PADRE (Aquí agregué las comillas a claveProveedor)
    INSERT INTO "Proveedores" ("claveProveedor", "direccion", "tipo_proveedor", "telefono", "estado")
    VALUES (p_nueva_clave, TRIM(p_direccion), UPPER(TRIM(p_tipo_proveedor)), TRIM(p_telefono), p_estado);

    -- 3. LÓGICA DE EXCLUSIÓN SEGÚN TIPO
    -- ==========================================================
    IF UPPER(TRIM(p_tipo_proveedor)) = 'EMPRESA' THEN
        
        -- Candado: Si es Empresa, los campos de Independiente DEBEN ser NULL o vacíos
        IF NULLIF(TRIM(p_nombre), '') IS NOT NULL OR 
           NULLIF(TRIM(p_apellidoPaterno), '') IS NOT NULL OR 
           NULLIF(TRIM(p_apellidoMaterno), '') IS NOT NULL OR 
           NULLIF(TRIM(p_tipoServicio), '') IS NOT NULL THEN
            RAISE EXCEPTION 'Error: Un proveedor de tipo EMPRESA no puede tener datos de persona física (Nombres/Apellidos).';
        END IF;

        -- Validación de campos requeridos para Empresa
        IF NULLIF(TRIM(p_razonSocial), '') IS NULL OR NULLIF(TRIM(p_rfc), '') IS NULL THEN
            RAISE EXCEPTION 'Razón Social y RFC son obligatorios para EMPRESA';
        END IF;

        INSERT INTO "Empresas" ("claveProveedor", "razonSocial", "rfc")
        VALUES (p_nueva_clave, TRIM(p_razonSocial), UPPER(TRIM(p_rfc)));

    ELSIF UPPER(TRIM(p_tipo_proveedor)) = 'INDEPENDIENTE' THEN
        
        -- Candado: Si es Independiente, los campos de Empresa DEBEN ser NULL o vacíos
        IF NULLIF(TRIM(p_razonSocial), '') IS NOT NULL OR 
           NULLIF(TRIM(p_rfc), '') IS NOT NULL THEN
            RAISE EXCEPTION 'Error: Un proveedor de tipo INDEPENDIENTE no puede tener datos de Razón Social o RFC.';
        END IF;

        -- Validación de campos requeridos para Independiente
        IF NULLIF(TRIM(p_nombre), '') IS NULL OR 
           NULLIF(TRIM(p_apellidoPaterno), '') IS NULL OR 
           NULLIF(TRIM(p_tipoServicio), '') IS NULL THEN
            RAISE EXCEPTION 'Nombre, Apellido Paterno y Tipo de Servicio son obligatorios para INDEPENDIENTE';
        END IF;

        INSERT INTO "Independientes" ("claveProveedor", "nombre", "apellidoPaterno", "apellidoMaterno", "tipoServicio")
        VALUES (p_nueva_clave, TRIM(p_nombre), TRIM(p_apellidoPaterno), TRIM(p_apellidoMaterno), TRIM(p_tipoServicio));

    ELSE
        RAISE EXCEPTION 'Tipo de proveedor no válido. Use EMPRESA o INDEPENDIENTE.';
    END IF;

    RAISE NOTICE 'Proveedor registrado con clave %.', p_nueva_clave;
END;
$$;

SELECT*FROM "Independientes"

CREATE OR REPLACE PROCEDURE actualizar_proveedor(
    p_claveProveedor  VARCHAR(18),
    p_direccion       VARCHAR DEFAULT NULL,
    p_telefono        VARCHAR DEFAULT NULL,
    p_estado          BOOLEAN DEFAULT NULL,
    p_tipo_proveedor  VARCHAR DEFAULT NULL, -- 'EMPRESA' o 'INDEPENDIENTE'
    -- Campos EMPRESA
    p_razonSocial     VARCHAR DEFAULT NULL,
    p_rfc             VARCHAR DEFAULT NULL,
    -- Campos INDEPENDIENTE
    p_nombre          VARCHAR DEFAULT NULL,
    p_apellidoPaterno VARCHAR DEFAULT NULL,
    p_apellidoMaterno VARCHAR DEFAULT NULL,
    p_tipoServicio    VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_tipo_actual  VARCHAR(15);
    v_tipo_final   VARCHAR(15);
BEGIN
    -- ==========================================================
    -- 1. VERIFICAR EXISTENCIA Y TIPO ACTUAL
    -- ==========================================================
    SELECT "tipo_proveedor" INTO v_tipo_actual
    FROM "Proveedores" WHERE "claveProveedor" = p_claveProveedor;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Error: El proveedor con clave % no existe.', p_claveProveedor;
    END IF;

    v_tipo_final := UPPER(TRIM(COALESCE(p_tipo_proveedor, v_tipo_actual)));

    -- ==========================================================
    -- 2. CANDADOS DE EXCLUSIÓN MUTUA
    -- ==========================================================
    IF v_tipo_final = 'EMPRESA' THEN
        IF NULLIF(TRIM(p_nombre), '') IS NOT NULL OR 
           NULLIF(TRIM(p_apellidoPaterno), '') IS NOT NULL OR 
           NULLIF(TRIM(p_apellidoMaterno), '') IS NOT NULL OR 
           NULLIF(TRIM(p_tipoServicio), '') IS NOT NULL THEN
            RAISE EXCEPTION 'Error: No se pueden enviar datos de Persona Física para un proveedor de tipo EMPRESA.';
        END IF;
    
    ELSIF v_tipo_final = 'INDEPENDIENTE' THEN
        IF NULLIF(TRIM(p_razonSocial), '') IS NOT NULL OR 
           NULLIF(TRIM(p_rfc), '') IS NOT NULL THEN
            RAISE EXCEPTION 'Error: No se pueden enviar datos de Empresa para un proveedor de tipo INDEPENDIENTE.';
        END IF;
    END IF;

    -- ==========================================================
    -- 3. VALIDACIÓN DE FORMATOS
    -- ==========================================================
    IF p_telefono IS NOT NULL AND TRIM(p_telefono) !~ '^[0-9]{10}$' THEN
        RAISE EXCEPTION 'El TELÉFONO debe contener exactamente 10 dígitos numéricos.';
    END IF;

    -- ==========================================================
    -- 4. ACTUALIZAR TABLA MAESTRA
    -- ==========================================================
    UPDATE "Proveedores"
    SET "direccion"      = COALESCE(NULLIF(TRIM(p_direccion), ''), "direccion"),
        "telefono"       = COALESCE(NULLIF(TRIM(p_telefono), ''), "telefono"),
        "estado"         = COALESCE(p_estado, "estado"),
        "tipo_proveedor" = v_tipo_final
    WHERE "claveProveedor" = p_claveProveedor;

    -- ==========================================================
    -- 5. LÓGICA DE MIGRACIÓN O ACTUALIZACIÓN DE HIJAS
    -- ==========================================================
    IF v_tipo_actual <> v_tipo_final THEN
        -- CASO A: CAMBIO DE TIPO
        IF v_tipo_actual = 'EMPRESA' THEN
            DELETE FROM "Empresas" WHERE "claveProveedor" = p_claveProveedor;
        ELSE
            DELETE FROM "Independientes" WHERE "claveProveedor" = p_claveProveedor;
        END IF;

        IF v_tipo_final = 'EMPRESA' THEN
            IF NULLIF(TRIM(p_razonSocial), '') IS NULL OR NULLIF(TRIM(p_rfc), '') IS NULL THEN
                RAISE EXCEPTION 'Para migrar a EMPRESA se requiere Razón Social y RFC.';
            END IF;
            INSERT INTO "Empresas" ("claveProveedor", "razonSocial", "rfc")
            VALUES (p_claveProveedor, TRIM(p_razonSocial), UPPER(TRIM(p_rfc)));
        ELSE
            IF NULLIF(TRIM(p_nombre), '') IS NULL OR NULLIF(TRIM(p_apellidoPaterno), '') IS NULL THEN
                RAISE EXCEPTION 'Para migrar a INDEPENDIENTE se requiere Nombre y Apellido Paterno.';
            END IF;
            INSERT INTO "Independientes" ("claveProveedor", "nombre", "apellidoPaterno", "apellidoMaterno", "tipoServicio")
            VALUES (p_claveProveedor, TRIM(p_nombre), TRIM(p_apellidoPaterno), TRIM(p_apellidoMaterno), TRIM(p_tipoServicio));
        END IF;
    
    ELSE
        -- CASO B: MISMO TIPO
        IF v_tipo_final = 'EMPRESA' THEN
            UPDATE "Empresas"
            SET "razonSocial" = COALESCE(NULLIF(TRIM(p_razonSocial), ''), "razonSocial"),
                "rfc"         = COALESCE(NULLIF(UPPER(TRIM(p_rfc)), ''), "rfc")
            WHERE "claveProveedor" = p_claveProveedor;
        ELSE
            UPDATE "Independientes"
            SET "nombre"          = COALESCE(NULLIF(TRIM(p_nombre), ''), "nombre"),
                "apellidoPaterno" = COALESCE(NULLIF(TRIM(p_apellidoPaterno), ''), "apellidoPaterno"),
                "apellidoMaterno" = COALESCE(TRIM(p_apellidoMaterno), "apellidoMaterno"),
                "tipoServicio"    = COALESCE(NULLIF(TRIM(p_tipoServicio), ''), "tipoServicio")
            WHERE "claveProveedor" = p_claveProveedor;
        END IF;
    END IF;

    RAISE NOTICE 'Proveedor % actualizado exitosamente.', p_claveProveedor;
END;
$$;

CREATE OR REPLACE PROCEDURE eliminar_proveedor(
    p_claveProveedor VARCHAR(18)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_nombre_mostrar TEXT;
    v_tipo           VARCHAR(15);
    v_tiene_movimientos BOOLEAN;
BEGIN
    -- ==========================================================
    -- 1. OBTENER DATOS Y VALIDAR EXISTENCIA
    -- ==========================================================
    SELECT tipo_proveedor INTO v_tipo
    FROM "Proveedores" 
    WHERE "claveProveedor" = p_claveProveedor;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Error: El proveedor con clave % no existe.', p_claveProveedor;
    END IF;

    -- Obtener un nombre para el mensaje informativo
    IF v_tipo = 'EMPRESA' THEN
        SELECT "razonSocial" INTO v_nombre_mostrar FROM "Empresas" WHERE "claveProveedor" = p_claveProveedor;
    ELSE
        SELECT nombre || ' ' || "apellidoPaterno" INTO v_nombre_mostrar FROM "Independientes" WHERE "claveProveedor" = p_claveProveedor;
    END IF;

    -- ==========================================================
    -- 2. VALIDAR VÍNCULOS (Productos o Historial)
    -- ==========================================================
    -- Verificamos si el proveedor está siendo usado en la tabla Productos
    -- (Ajustado según tu mapeo de EF Core)
    SELECT EXISTS (
        SELECT 1 FROM "Productos" WHERE "claveProveedor" = p_claveProveedor
        -- Puedes añadir aquí UNION SELECT 1 FROM "Entradas" si ya tienes esa tabla
    ) INTO v_tiene_movimientos;

    -- ==========================================================
    -- 3. DECISIÓN DE ELIMINACIÓN
    -- ==========================================================
    IF v_tiene_movimientos THEN
        -- Si hay rastro, hacemos Baja Lógica (desactivar para no romper integridad)
        UPDATE "Proveedores" SET estado = FALSE WHERE "claveProveedor" = p_claveProveedor;
        RAISE NOTICE 'Aviso: El proveedor "%" está vinculado a productos. Se ha DESACTIVADO (estado = FALSE).', v_nombre_mostrar;
    ELSE
        -- Si está limpio, hacemos Baja Física
        -- Primero borramos de la tabla hija por la llave foránea
        IF v_tipo = 'EMPRESA' THEN
            DELETE FROM "Empresas" WHERE "claveProveedor" = p_claveProveedor;
        ELSE
            DELETE FROM "Independientes" WHERE "claveProveedor" = p_claveProveedor;
        END IF;

        -- Al final borramos de la tabla padre
        DELETE FROM "Proveedores" WHERE "claveProveedor" = p_claveProveedor;
        
        RAISE NOTICE 'Éxito: El proveedor "%" ha sido ELIMINADO permanentemente.', v_nombre_mostrar;
    END IF;

END;
$$;


SELECT*FROM "Proveedores"

CREATE OR REPLACE PROCEDURE insertar_categoria(
    p_nombre VARCHAR,
    p_descripcion VARCHAR,
    INOUT p_nueva_clave VARCHAR
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. Generar la clave usando la función que creamos
    p_nueva_clave := generar_clave_categoria(); 

    -- 2. INSERTAR solo en las columnas que existen en tu Entity
    INSERT INTO "Categorias" ("claveCategoria", "nombre", "descripcion")
    VALUES (
        p_nueva_clave, 
        TRIM(p_nombre), 
        TRIM(p_descripcion)
    );

    RAISE NOTICE 'Categoría "%" registrada con éxito.', p_nombre;
END;
$$;

CREATE OR REPLACE PROCEDURE actualizar_categoria(
    p_claveCategoria VARCHAR(18),
    p_nombre          VARCHAR DEFAULT NULL,
    p_descripcion     VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- Verificar existencia con comillas
    IF NOT EXISTS (SELECT 1 FROM "Categorias" WHERE "claveCategoria" = p_claveCategoria) THEN
        RAISE EXCEPTION 'Error: La categoría con clave % no existe.', p_claveCategoria;
    END IF;

    -- Actualización con comillas en tablas y campos
    UPDATE "Categorias"
    SET "nombre" = COALESCE(NULLIF(TRIM(p_nombre), ''), "nombre"),
        "descripcion" = COALESCE(NULLIF(TRIM(p_descripcion), ''), "descripcion")
    WHERE "claveCategoria" = p_claveCategoria;

    RAISE NOTICE 'Categoría % actualizada correctamente.', p_claveCategoria;
END;
$$;


CREATE OR REPLACE PROCEDURE "insertar_unidad_medida"(
    p_nombreUnidad  VARCHAR, 
    p_abreviatura   VARCHAR,
    p_tipoStock     VARCHAR,
    p_estado        BOOLEAN DEFAULT TRUE,
    INOUT p_nueva_clave VARCHAR DEFAULT NULL 
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_nombre_norm  VARCHAR;
    v_abrev_norm   VARCHAR;
BEGIN
    -- 1. NORMALIZACIÓN (Limpieza de espacios y ajuste de caja)
    v_nombre_norm := UPPER(TRIM(p_nombreUnidad));
    v_abrev_norm  := LOWER(TRIM(p_abreviatura));

    -- 2. CANDADO: EVITAR NULLS Y VACÍOS
    IF NULLIF(v_nombre_norm, '') IS NULL OR NULLIF(v_abrev_norm, '') IS NULL THEN
        RAISE EXCEPTION 'Operación cancelada: El nombre y la abreviatura son obligatorios.'
        USING ERRCODE = 'P0001';
    END IF;

    -- 3. VALIDACIÓN DE PERTENENCIA (Los que mencionaste que faltaban)
    IF v_nombre_norm NOT IN ('KILOGRAMOS', 'PIEZAS', 'PAQUETES', 'GRAMOS') THEN
        RAISE EXCEPTION 'Error: El nombre "%" no es válido para el catálogo.', p_nombreUnidad
        USING ERRCODE = 'P0001';
    END IF;

    IF v_abrev_norm NOT IN ('kg', 'pz', 'paq', 'g') THEN
        RAISE EXCEPTION 'Error: La abreviatura "%" no es válida.', p_abreviatura
        USING ERRCODE = 'P0001';
    END IF;

    IF LOWER(TRIM(p_tipoStock)) NOT IN ('entero', 'decimal') THEN
        RAISE EXCEPTION 'Error: El tipo de stock "%" no es válido.', p_tipoStock
        USING ERRCODE = 'P0001';
    END IF;

    -- 4. VALIDACIÓN DE CORRESPONDENCIA (Asegurar que coincidan entre sí)
    IF NOT (
        (v_nombre_norm = 'KILOGRAMOS' AND v_abrev_norm = 'kg') OR
        (v_nombre_norm = 'GRAMOS'     AND v_abrev_norm = 'g')  OR
        (v_nombre_norm = 'PIEZAS'     AND v_abrev_norm = 'pz') OR
        (v_nombre_norm = 'PAQUETES'   AND v_abrev_norm = 'paq')
    ) THEN
        RAISE EXCEPTION 'Error de concordancia: La unidad "%" no corresponde legalmente con la abreviatura "%".', 
            p_nombreUnidad, p_abreviatura
        USING ERRCODE = 'P0001';
    END IF;

    -- 5. VALIDACIÓN DE DUPLICADOS (Evitar redundancia)
    IF EXISTS (
        SELECT 1 FROM "UnidadMedidas" 
        WHERE "nombreUnidad" = v_nombre_norm::"nombre_unidad_enum"
           OR "abreviatura" = v_abrev_norm::"abreviatura_unidad_enum"
    ) THEN
        RAISE EXCEPTION 'Conflicto: La unidad "%" o su abreviatura ya existen en el catálogo.', v_nombre_norm
        USING ERRCODE = 'P0003';
    END IF;

    -- 6. GENERACIÓN DE CLAVE E INSERCIÓN
    p_nueva_clave := "generar_clave_unidad"();

    INSERT INTO "UnidadMedidas" (
        "claveUnidad", 
        "nombreUnidad", 
        "abreviatura", 
        "tipoStock", 
        "estado"
    )
    VALUES (
        p_nueva_clave, 
        v_nombre_norm::"nombre_unidad_enum", 
        v_abrev_norm::"abreviatura_unidad_enum", 
        LOWER(TRIM(p_tipoStock))::"tipo_stock_enum", 
        COALESCE(p_estado, TRUE)
    );

    RAISE NOTICE 'Unidad registrada exitosamente con clave: %', p_nueva_clave;
END;
$$;

CREATE OR REPLACE PROCEDURE eliminar_unidad_medida(
    p_claveUnidad VARCHAR(18)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_en_uso BOOLEAN;
BEGIN
    -- 1. Verificar si la unidad existe
    IF NOT EXISTS (SELECT 1 FROM "UnidadMedidas" WHERE "claveUnidad" = p_claveUnidad) THEN
        RAISE EXCEPTION 'Error: No se encontró ninguna unidad con la clave %.', p_claveUnidad;
    END IF;

    -- 2. Verificar si hay productos que dependen de esta unidad
    -- Nota: En tu Snapshot, la columna en Productos es "claveUnidadMedida"
    SELECT EXISTS (
        SELECT 1 FROM "Productos" WHERE "claveUnidadMedida" = p_claveUnidad
    ) INTO v_en_uso;

    -- 3. Acción según el caso
    IF v_en_uso THEN
        -- Si está en uso, baja lógica para no romper la integridad referencial
        UPDATE "UnidadMedidas" SET "estado" = FALSE WHERE "claveUnidad" = p_claveUnidad;
        RAISE NOTICE 'La unidad está en uso por productos. No se puede eliminar, pero se ha DESACTIVADO (estado = FALSE).';
    ELSE
        -- Si nadie la usa, eliminación física
        DELETE FROM "UnidadMedidas" WHERE "claveUnidad" = p_claveUnidad;
        RAISE NOTICE 'Unidad de medida eliminada físicamente con éxito.';
    END IF;
END;
$$;

CREATE OR REPLACE PROCEDURE insertar_unidad_venta(
    p_nombreUnidad  VARCHAR,
    p_abreviatura   VARCHAR,
    p_tipoValor     VARCHAR,
    p_estado        BOOLEAN DEFAULT TRUE,
    -- AGREGAMOS: El parámetro de salida
    INOUT p_nueva_clave VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. VALIDACIÓN: NO NULLS / NO VACÍOS
    IF NULLIF(TRIM(p_nombreUnidad), '') IS NULL OR 
       NULLIF(TRIM(p_abreviatura), '') IS NULL OR 
       NULLIF(TRIM(p_tipoValor), '') IS NULL THEN
        RAISE EXCEPTION 'Error: Nombre, Abreviatura y Tipo de Valor son obligatorios.';
    END IF;

    -- 2. VALIDACIÓN DE NOMBRE
    IF UPPER(TRIM(p_nombreUnidad)) NOT IN ('KILOGRAMOS', 'GRAMOS', 'PAQUETES', 'PIEZAS', 'CAJAS', 'COSTAL', 'PELOTA') THEN
        RAISE EXCEPTION 'Error: El nombre "%" no es válido.', p_nombreUnidad;
    END IF;

    -- 3. VALIDACIÓN DE ABREVIATURA
    IF TRIM(p_abreviatura) NOT IN ('kg', 'g', 'paq', 'pz', 'Caj', 'Cos', 'Pel') THEN
        RAISE EXCEPTION 'Error: La abreviatura "%" no es válida.', p_abreviatura;
    END IF;

    -- 4. GENERACIÓN DE CLAVE
    p_nueva_clave := generar_clave_unidadVenta();

    -- 5. INSERCIÓN CON CASTEO
    -- Usamos comillas en "UnidadVenta" para respetar el nombre que cree EF Core
    INSERT INTO "UnidadVentas" ("claveUnidadVenta", "nombreUnidad", "abreviatura", "tipoValor", "estado")
    VALUES (
        p_nueva_clave, 
        UPPER(TRIM(p_nombreUnidad))::nombre_unidad_venta_enum, 
        TRIM(p_abreviatura)::abreviatura_unidad_venta_enum, 
        LOWER(TRIM(p_tipoValor))::tipo_valor_enum, 
        COALESCE(p_estado, TRUE)
    );

    RAISE NOTICE 'Unidad de Venta "%" registrada con éxito bajo la clave %.', p_nombreUnidad, p_nueva_clave;
END;
$$;

SELECT*FROM "UnidadVentas"


CREATE OR REPLACE PROCEDURE eliminar_unidad_venta(
    p_claveUnidadVenta VARCHAR(18)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_en_uso_productos BOOLEAN;
    v_en_uso_ventas    BOOLEAN;
BEGIN
    -- 1. Verificar si la unidad existe
    IF NOT EXISTS (SELECT 1 FROM UnidadVentas WHERE claveUnidadVenta = p_claveUnidadVenta) THEN
        RAISE EXCEPTION 'Error: La unidad de venta con clave % no existe.', p_claveUnidadVenta;
    END IF;

    -- 2. Verificar si algún producto la tiene asignada actualmente
    SELECT EXISTS (
        SELECT 1 FROM Productos WHERE claveUnidadVenta = p_claveUnidadVenta
    ) INTO v_en_uso_productos;

    -- 3. Verificar si ya existen registros en el detalle de ventas (historial)
    -- Nota: Ajusta el nombre de la tabla 'DetalleVentas' según tu esquema
    SELECT EXISTS (
        SELECT 1 FROM DetalleVentas WHERE claveUnidadVenta = p_claveUnidadVenta
    ) INTO v_en_uso_ventas;

    -- 4. Toma de decisión
    IF v_en_uso_productos OR v_en_uso_ventas THEN
        -- Si está en uso, protegemos la integridad histórica desactivándola
        UPDATE UnidadVentas 
        SET estado = FALSE 
        WHERE claveUnidadVenta = p_claveUnidadVenta;
        
        RAISE NOTICE 'La unidad de venta está vinculada a registros de inventario o ventas. Se ha DESACTIVADO para evitar errores en el historial.';
    ELSE
        -- Si es una unidad nueva que nunca se usó, se borra físicamente
        DELETE FROM UnidadVentas 
        WHERE claveUnidadVenta = p_claveUnidadVenta;
        
        RAISE NOTICE 'Éxito: Unidad de venta eliminada permanentemente del catálogo.';
    END IF;
END;
$$;



CREATE OR REPLACE PROCEDURE eliminar_unidad_venta(
    p_claveUnidadVenta VARCHAR(18)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_en_uso_productos BOOLEAN;
    v_en_uso_ventas    BOOLEAN;
BEGIN
    -- 1. Verificar si la unidad existe
    IF NOT EXISTS (SELECT 1 FROM "UnidadVentas" WHERE "claveUnidadVenta" = p_claveUnidadVenta) THEN
        RAISE EXCEPTION 'Error: La unidad de venta con clave % no existe.', p_claveUnidadVenta;
    END IF;

    -- 2. Verificar si algún producto la tiene asignada actualmente en la tabla "Productos"
    SELECT EXISTS (
        SELECT 1 FROM "Productos" WHERE "claveUnidadVenta" = p_claveUnidadVenta
    ) INTO v_en_uso_productos;

    -- 3. Verificar si existen registros en el historial (Ejemplo: "DetalleVentas")
    -- Si la tabla aún no existe en tu migración, puedes comentar este bloque
    SELECT EXISTS (
        SELECT 1 
        FROM information_schema.tables 
        WHERE table_name = 'DetalleVentas'
    ) INTO v_en_uso_ventas;

    IF v_en_uso_ventas THEN
        SELECT EXISTS (
            SELECT 1 FROM "DetalleVentas" WHERE "claveUnidadVenta" = p_claveUnidadVenta
        ) INTO v_en_uso_ventas;
    ELSE
        v_en_uso_ventas := FALSE;
    END IF;

    -- 4. Toma de decisión
    IF v_en_uso_productos OR v_en_uso_ventas THEN
        -- Baja lógica para proteger la integridad referencial
        UPDATE "UnidadVentas" 
        SET "estado" = FALSE 
        WHERE "claveUnidadVenta" = p_claveUnidadVenta;
        
        RAISE NOTICE 'La unidad de venta está vinculada a registros. Se ha DESACTIVADO (estado = FALSE).';
    ELSE
        -- Baja física si no hay dependencias
        DELETE FROM "UnidadVentas" 
        WHERE "claveUnidadVenta" = p_claveUnidadVenta;
        
        RAISE NOTICE 'Éxito: Unidad de venta eliminada permanentemente del catálogo.';
    END IF;
END;
$$;


CREATE OR REPLACE PROCEDURE insertar_unidad_compra(
    p_nombre_unidad VARCHAR,
    p_abreviatura   VARCHAR,
    p_tipo_stock    VARCHAR,
    p_estado        BOOLEAN DEFAULT TRUE,
    -- AGREGAMOS: Parámetro de salida
    INOUT p_nueva_clave VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. VALIDACIÓN: NO NULLS / NO VACÍOS
    IF NULLIF(TRIM(p_nombre_unidad), '') IS NULL OR 
       NULLIF(TRIM(p_abreviatura), '') IS NULL OR 
       NULLIF(TRIM(p_tipo_stock), '') IS NULL THEN
        RAISE EXCEPTION 'Error: Nombre, Abreviatura y Tipo de Stock son obligatorios.';
    END IF;

    -- 2. VALIDACIÓN DE VALORES (Uso de INITCAP y LOWER para normalizar)
    IF INITCAP(TRIM(p_nombre_unidad)) NOT IN ('Kilogramo', 'Pieza', 'Paquete', 'Caja', 'Costal', 'Pelota', 'Gramo') THEN
        RAISE EXCEPTION 'Error: El nombre "%" no es válido.', p_nombre_unidad;
    END IF;

    -- 3. GENERACIÓN DE CLAVE
    p_nueva_clave := generar_clave_unidadCompra();

    -- 4. INSERCIÓN
    -- Usamos "UnidadCompras" (con comillas y plural para EF Core)
    INSERT INTO "UnidadCompras" ("claveUnidadCompra", "nombre_unidad", "abreviatura", "tipo_stock", "estado")
    VALUES (
        p_nueva_clave, 
        INITCAP(TRIM(p_nombre_unidad))::tipo_unidad_nuevo, 
        LOWER(TRIM(p_abreviatura))::abreviatura_unidad_nuevo, 
        LOWER(TRIM(p_tipo_stock))::tipo_valor_enum, 
        COALESCE(p_estado, TRUE)
    );

    RAISE NOTICE 'Unidad de Compra registrada: %', p_nueva_clave;
END;
$$;

CREATE OR REPLACE PROCEDURE insertar_producto(
    p_nombre            VARCHAR(100),
    p_descripcion       VARCHAR(255),
    p_precio            NUMERIC(10,2), 
    p_codigo_barras     VARCHAR(13),
    p_tipo_producto     VARCHAR(15),
    p_cantidad          NUMERIC(10,2),
    p_caducidad         BOOLEAN,
    p_claveCategoria    VARCHAR(18),
    p_claveUnidadMedida VARCHAR(18),
    p_claveUnidadVenta  VARCHAR(18),
    p_claveProveedor    VARCHAR(18),
    p_presentacion      VARCHAR(20),
    p_imagen            TEXT,          -- Campo Imagen añadido
    p_margen_ganancia   NUMERIC(5,2) DEFAULT 1.30, 
    p_precio_venta      NUMERIC(10,2) DEFAULT NULL,
    p_estado            BOOLEAN DEFAULT TRUE,
    INOUT p_claveProducto VARCHAR(18) DEFAULT NULL -- Mantener INOUT para retorno a C#
)
LANGUAGE plpgsql
AS $$
DECLARE
    tipo_stock           tipo_stock_enum; 
    proveedor_final      VARCHAR(18);
    tipo_proveedor_db    VARCHAR(15);
    v_precio_venta_final NUMERIC(10,2);
    v_margen_aplicado    NUMERIC(5,2);
    v_existe_check       BOOLEAN;
    v_nombre_base        TEXT;
    v_nombre_venta       TEXT;
BEGIN
    -- ==========================================================
    -- 1. ADUANA DE CAMPOS NULOS O VACÍOS
    -- ==========================================================
    IF NULLIF(TRIM(p_nombre), '') IS NULL THEN
        RAISE EXCEPTION 'Error: El NOMBRE es obligatorio.';
    END IF;

    IF NULLIF(TRIM(p_descripcion), '') IS NULL THEN
        RAISE EXCEPTION 'Error: La DESCRIPCIÓN es obligatoria.';
    END IF;

    IF p_precio <= 0 THEN
        RAISE EXCEPTION 'Error: El COSTO debe ser mayor a 0.';
    END IF;

    -- Validación de formato de Imagen (Opcional: verificar si es URL básica)
    IF p_imagen IS NOT NULL AND TRIM(p_imagen) <> '' THEN
        IF p_imagen !~* '^https?://.+' THEN
            RAISE NOTICE 'Aviso: El formato de la URL de imagen no parece estándar.';
        END IF;
    END IF;

    -- ==========================================================
    -- 2. VALIDACIÓN DE EXISTENCIA EN CATÁLOGOS (Nomenclatura intacta + Comillas)
    -- ==========================================================
    SELECT EXISTS(SELECT 1 FROM "Categorias" WHERE "claveCategoria" = p_claveCategoria) INTO v_existe_check;
    IF NOT v_existe_check THEN
        RAISE EXCEPTION 'Error: La categoría % no existe.', p_claveCategoria;
    END IF;

    SELECT EXISTS(SELECT 1 FROM "UnidadVentas" WHERE "claveUnidadVenta" = p_claveUnidadVenta) INTO v_existe_check;
    IF NOT v_existe_check THEN
        RAISE EXCEPTION 'Error: La unidad de venta % no existe.', p_claveUnidadVenta;
    END IF;

    -- ==========================================================
    -- 2.1 VALIDACIÓN DE COHERENCIA (Tu lógica de negocio)
    -- ==========================================================
    SELECT UPPER("nombreUnidad"::text) INTO v_nombre_base FROM "UnidadMedidas" WHERE "claveUnidad" = p_claveUnidadMedida;
    SELECT UPPER("nombreUnidad"::text) INTO v_nombre_venta FROM "UnidadVentas" WHERE "claveUnidadVenta" = p_claveUnidadVenta;

    IF v_nombre_base = 'PIEZAS' AND v_nombre_venta IN ('KILOGRAMOS', 'GRAMOS', 'COSTAL', 'PAQUETES') THEN
        RAISE EXCEPTION 'Error: Producto en PIEZAS incompatible con venta por %', v_nombre_venta;
    ELSIF v_nombre_base = 'KILOGRAMOS' AND v_nombre_venta IN ('PIEZAS', 'PAQUETES', 'CAJAS', 'PELOTA') THEN
        RAISE EXCEPTION 'Error: Producto en KILOGRAMOS incompatible con venta por %', v_nombre_venta;
    ELSIF v_nombre_base = 'GRAMOS' AND v_nombre_venta IN ('PIEZAS', 'PAQUETES', 'CAJAS', 'PELOTA', 'KILOGRAMOS') THEN
        RAISE EXCEPTION 'Error: Producto en GRAMOS incompatible con venta por %', v_nombre_venta;
    ELSIF v_nombre_base = 'PAQUETES' AND v_nombre_venta IN ('KILOGRAMOS', 'GRAMOS', 'PIEZAS', 'COSTAL') THEN
        RAISE EXCEPTION 'Error: El PAQUETE no se puede vender por %', v_nombre_venta;
    END IF;

    -- ==========================================================
    -- 3. LÓGICA DE NEGOCIO
    -- ==========================================================
    v_margen_aplicado := COALESCE(p_margen_ganancia, 1.30);
    
    IF v_margen_aplicado < 1.0 OR v_margen_aplicado > 3.0 THEN
        RAISE EXCEPTION 'Error: Margen de ganancia (%) fuera de rango (1.0 - 3.0).', v_margen_aplicado;
    END IF;

    -- Generación de clave
    p_claveProducto := generar_clave_producto();

    IF p_precio_venta IS NULL OR p_precio_venta = 0 THEN
        v_precio_venta_final := ROUND((p_precio * v_margen_aplicado), 2);
    ELSE
        IF p_precio_venta < p_precio THEN
            RAISE EXCEPTION 'Error: Precio venta ($%) menor al costo ($%).', p_precio_venta, p_precio;
        END IF;
        v_precio_venta_final := p_precio_venta;
    END IF;

    -- Validación de Proveedor
    IF p_tipo_producto = 'Individual' THEN
        IF p_claveProveedor IS NOT NULL THEN
            RAISE EXCEPTION 'Error: Tipo Individual no permite proveedor.';
        END IF;
        proveedor_final := NULL;
    ELSE
        IF p_claveProveedor IS NULL THEN
            RAISE EXCEPTION 'Error: Tipo % requiere proveedor.', p_tipo_producto;
        END IF;

        SELECT "tipo_proveedor" INTO tipo_proveedor_db FROM "Proveedores" WHERE "claveProveedor" = p_claveProveedor;

        IF tipo_proveedor_db IS NULL THEN
            RAISE EXCEPTION 'Error: El proveedor % no existe.', p_claveProveedor;
        END IF;

        IF UPPER(tipo_proveedor_db) <> UPPER(p_tipo_producto) THEN
            RAISE EXCEPTION 'Error: Discrepancia de tipo entre producto y proveedor.';
        END IF;
        proveedor_final := p_claveProveedor;
    END IF;

    -- Validación de Stock según Unidad de Medida
    SELECT "tipoStock"::tipo_stock_enum INTO tipo_stock 
    FROM "UnidadMedidas" 
    WHERE "claveUnidad" = p_claveUnidadMedida AND "estado" = TRUE;

    IF tipo_stock IS NULL THEN
        RAISE EXCEPTION 'Error: Unidad de medida base inexistente o inactiva.';
    END IF;

    IF p_cantidad < 0 THEN 
        RAISE EXCEPTION 'Error: La cantidad no puede ser negativa.';
    END IF;

    IF tipo_stock = 'entero' AND p_cantidad <> ROUND(p_cantidad) THEN
        RAISE EXCEPTION 'Error: Unidades enteras no aceptan decimales.';
    END IF;

    -- ==========================================================
    -- 4. INSERCIONES FINALES (Nomenclatura Exacta)
    -- ==========================================================
    INSERT INTO "Productos" (
        "claveProducto", "nombre", "descripcion", "precio",
        "codigo_barras", "tipo_producto", "cantidad", "caducidad",
        "claveCategoria", "claveUnidadMedida", "claveUnidadVenta", 
        "claveProveedor", "margen_ganancia", "precio_venta", "Imagen", "estado"
    )
    VALUES (
        p_claveProducto, TRIM(p_nombre), TRIM(p_descripcion), p_precio,
        TRIM(p_codigo_barras), p_tipo_producto, p_cantidad, p_caducidad,
        p_claveCategoria, p_claveUnidadMedida, p_claveUnidadVenta, 
        proveedor_final, v_margen_aplicado, v_precio_venta_final, p_imagen, p_estado
    );

    IF p_tipo_producto <> 'Individual' AND proveedor_final IS NOT NULL THEN
        INSERT INTO "ProductoProveedor" ("claveProducto", "claveProveedor", "presentacion")
        VALUES (p_claveProducto, proveedor_final, TRIM(p_presentacion));
    END IF;

    RAISE NOTICE 'Éxito: Producto % registrado.', p_claveProducto;
END;
$$;


SELECT*FROM "UnidadMedidas"
SELECT*FROM

SELECT*FROM "Categorias" 

CREATE OR REPLACE PROCEDURE actualizar_producto(
    p_claveProducto      VARCHAR(18),
    p_nombre             VARCHAR(100),
    p_descripcion        VARCHAR(255),
    p_precio_costo       NUMERIC(10,2),
    p_margen_ganancia    NUMERIC(5,2),
    p_precio_venta       NUMERIC(10,2),
    p_codigo_barras      VARCHAR(13),
    p_claveCategoria     VARCHAR(18),
    p_claveUnidadMedida  VARCHAR(18),
    p_claveUnidadVenta   VARCHAR(18),
    p_estado             BOOLEAN,
    p_imagen             TEXT,
	p_cantidad           NUMERIC(10,2) DEFAULT NULL
    p_presentacion       VARCHAR(20) DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_costo_actual       NUMERIC(10,2);
    v_venta_final        NUMERIC(10,2);
    v_stock_actual       NUMERIC(10,2);
    v_claveUM_Actual     VARCHAR(18);
    v_tipo_producto_db   VARCHAR(15);
    v_claveProv_db       VARCHAR(18);
BEGIN
    -- 1. VALIDACIÓN DE NULOS Y CAMPOS VACÍOS (Incluyendo Imagen)
    IF p_claveProducto IS NULL OR p_nombre IS NULL OR p_precio_costo IS NULL OR 
       p_margen_ganancia IS NULL OR p_claveCategoria IS NULL OR 
       p_claveUnidadMedida IS NULL OR p_claveUnidadVenta IS NULL OR 
       p_estado IS NULL THEN
        RAISE EXCEPTION 'Error: Todos los campos del producto son obligatorios para la actualización.';
    END IF;

    IF p_imagen IS NULL OR TRIM(p_imagen) = '' THEN
        SELECT "Imagen" INTO p_Imagen 
        FROM "Productos" 
        WHERE "claveProducto" = p_claveProducto;
    END IF;

    -- 2. VERIFICAR EXISTENCIA Y OBTENER DATOS DE CONTROL
    SELECT precio, cantidad, "claveUnidadMedida", "tipo_producto", "claveProveedor"
      INTO v_costo_actual, v_stock_actual, v_claveUM_Actual, v_tipo_producto_db, v_claveProv_db
      FROM "Productos" WHERE "claveProducto" = p_claveProducto;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Error: El producto % no existe.', p_claveProducto;
    END IF;

    -- 3. VALIDACIÓN DE COHERENCIA DE TIPO DE PRODUCTO
    -- Si el producto es Individual, no debería tener presentación ni proveedor en la tabla puente
    IF v_tipo_producto_db = 'Individual' AND (p_presentacion IS NOT NULL AND TRIM(p_presentacion) <> '') THEN
        RAISE EXCEPTION 'Aviso: El producto es de tipo "Individual" y no requiere proveedor ni presentación. Remueva la presentación para continuar.';
    END IF;

    -- 4. LÓGICA DE PRECIOS
    IF p_precio_venta IS NOT NULL AND p_precio_venta > 0 THEN
        v_venta_final := p_precio_venta;
    ELSE
        v_venta_final := ROUND((p_precio_costo * p_margen_ganancia), 2);
    END IF;

    -- 5. ACTUALIZACIÓN TABLA PRODUCTOS
    UPDATE "Productos"
    SET "nombre"            = p_nombre,
        "descripcion"       = p_descripcion,
        "precio"            = p_precio_costo,
        "margen_ganancia"   = p_margen_ganancia,
        "precio_venta"      = v_venta_final,
        "codigo_barras"     = p_codigo_barras,
        "claveCategoria"    = p_claveCategoria,
        "claveUnidadMedida" = p_claveUnidadMedida,
        "claveUnidadVenta"  = p_claveUnidadVenta,
        "Imagen"            = p_imagen,
        "estado"            = p_estado,
		"cantidad"          = COALESCE(p_cantidad, "cantidad")
    WHERE "claveProducto"   = p_claveProducto;

    -- 6. ACTUALIZACIÓN OPCIONAL DE LA TABLA PUENTE
    -- Solo se actualiza si NO es individual y se envió una presentación
    IF v_tipo_producto_db <> 'Individual' AND p_presentacion IS NOT NULL AND TRIM(p_presentacion) <> '' THEN
        UPDATE "ProductoProveedor"
        SET "presentacion" = TRIM(p_presentacion)
        WHERE "claveProducto" = p_claveProducto;
    END IF;

    RAISE NOTICE 'Actualización exitosa para %. Imagen verificada y precio venta: $%', p_claveProducto, v_venta_final;
END;
$$;


CREATE OR REPLACE PROCEDURE eliminar_producto(
    p_claveProducto VARCHAR(18)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_nombre        VARCHAR(100);
    v_stock_actual  NUMERIC(10,2);
    v_tiene_eventos BOOLEAN;
BEGIN
    -- 1. OBTENER DATOS Y VALIDAR EXISTENCIA
    SELECT nombre, cantidad INTO v_nombre, v_stock_actual
    FROM Productos 
    WHERE claveProducto = p_claveProducto;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Error: El producto % no existe.', p_claveProducto;
    END IF;

    -- 2. VALIDACIÓN DE STOCK FÍSICO
    -- Si hay mercancía, no se puede eliminar.
    IF v_stock_actual > 0 THEN
        RAISE EXCEPTION 'Bloqueo: El producto "%" tiene % en stock. Debe quedar en 0 antes de proceder.', v_nombre, v_stock_actual;
    END IF;

    -- 3. VALIDACIÓN DE "EVENTOS" (Ventas, Entradas o Salidas)
    -- Buscamos rastro en tus tres tablas clave
    SELECT EXISTS (
        SELECT 1 FROM DetalleVentas WHERE claveProducto = p_claveProducto
        UNION
        SELECT 1 FROM Entradas WHERE claveProducto = p_claveProducto
        UNION
        SELECT 1 FROM Salidas WHERE claveProducto = p_claveProducto
    ) INTO v_tiene_eventos;

    -- 4. DECISIÓN DE ELIMINACIÓN
    IF v_tiene_eventos THEN
        -- Si tiene rastro en Entradas, Salidas o Ventas, solo desactivamos
        UPDATE Productos SET estado = FALSE WHERE claveProducto = p_claveProducto;
        RAISE NOTICE 'Aviso: El producto % tiene historial de Entradas/Salidas/Ventas. Se ha DESACTIVADO.', v_nombre;
    ELSE
        -- Si está totalmente "limpio" (sin entradas ni salidas), borramos físicamente
        DELETE FROM ProductoProveedor WHERE claveProducto = p_claveProducto;
        DELETE FROM Productos WHERE claveProducto = p_claveProducto;
        RAISE NOTICE 'Éxito: El producto % ha sido ELIMINADO permanentemente al no contar con movimientos.', v_nombre;
    END IF;

END;
$$;

CREATE OR REPLACE FUNCTION funcion_trigger_codigo_barras()
RETURNS TRIGGER 
LANGUAGE plpgsql AS $$
BEGIN
    -- Si el código llega vacío desde el procedimiento, lo generamos aquí
    IF NEW.codigo_barras IS NULL OR TRIM(NEW.codigo_barras) = '' THEN
        NEW.codigo_barras := generar_codigo_barras_interno();
    END IF;
    
    -- IMPORTANTE: También podemos asegurar que el precio_venta 
    -- esté calculado por si acaso alguien hizo un INSERT manual
    IF NEW.precio_venta IS NULL THEN
        NEW.precio_venta := ROUND((NEW.precio * COALESCE(NEW.margen_ganancia, 1.30)), 2);
    END IF;

    RETURN NEW; -- Aquí es donde el registro "sale" del trigger hacia la tabla
END;
$$;

CREATE OR REPLACE PROCEDURE insertar_pedido(
    p_fecha_pedido    TIMESTAMP,
    p_estado          VARCHAR(20),
    p_observaciones   VARCHAR(150),
    p_claveEmpleado   VARCHAR(18),
    p_claveProveedor  VARCHAR(18),
    p_tipo_pedido     "tipo_pedido_enum",
    p_total           NUMERIC,
    INOUT p_nueva_clave VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $proc$
DECLARE
    v_empleado       VARCHAR(18);
    v_proveedor      VARCHAR(18);
    v_tipoProveedor  VARCHAR(20);
BEGIN
    -- 1. Validaciones de nulos con mensaje claro
    IF p_fecha_pedido IS NULL OR p_estado IS NULL OR p_observaciones IS NULL
       OR p_claveEmpleado IS NULL OR p_claveProveedor IS NULL 
       OR p_tipo_pedido IS NULL OR p_total IS NULL THEN
        RAISE EXCEPTION 'Operación cancelada: Faltan datos obligatorios para registrar el pedido.'
        USING ERRCODE = 'P0001';
    END IF;

    -- 2. Validación de lógica de negocio (Total)
    IF p_total <= 0 THEN
        RAISE EXCEPTION 'El monto total del pedido debe ser una cantidad positiva (mayor a 0).'
        USING ERRCODE = 'P0001';
    END IF;

    -- 3. Validar existencia del empleado
    SELECT e."claveEmpleado" INTO v_empleado
    FROM "Empleados" e
    WHERE e."claveEmpleado" = p_claveEmpleado;

    IF v_empleado IS NULL THEN
        RAISE EXCEPTION 'No se encontró al empleado con la clave %. Verifique los datos.', p_claveEmpleado
        USING ERRCODE = 'P0002'; -- Código para "No encontrado"
    END IF;

    -- 4. Validar existencia del proveedor
    SELECT pr."claveProveedor" INTO v_proveedor
    FROM "Proveedores" pr
    WHERE pr."claveProveedor" = p_claveProveedor;

    IF v_proveedor IS NULL THEN
        RAISE EXCEPTION 'El proveedor con clave % no existe en nuestra base de datos.', p_claveProveedor
        USING ERRCODE = 'P0002';
    END IF;

    -- 5. Determinar tipo de proveedor y validar consistencia
    IF EXISTS (SELECT 1 FROM "Empresas" e WHERE e."claveProveedor" = p_claveProveedor) THEN
        v_tipoProveedor := 'EMPRESA';
    ELSIF EXISTS (SELECT 1 FROM "Independientes" i WHERE i."claveProveedor" = p_claveProveedor) THEN
        v_tipoProveedor := 'INDEPENDIENTE';
    ELSE
        RAISE EXCEPTION 'Conflicto de clasificación: El proveedor % no está asignado como Empresa ni Independiente.', p_claveProveedor
        USING ERRCODE = 'P0003';
    END IF;

    -- 6. Validar que el tipo de pedido coincida
    IF v_tipoProveedor <> p_tipo_pedido::VARCHAR THEN
        RAISE EXCEPTION 'Inconsistencia de tipo: Está intentando generar un pedido de tipo % para un proveedor registrado como %.', 
            p_tipo_pedido, v_tipoProveedor
        USING ERRCODE = 'P0003';
    END IF;

    -- 7. Generar clave y registro final
    p_nueva_clave := "generar_clave_pedido"();

    INSERT INTO "Pedidos" (
        "clavePedido", "fecha_pedido", "estado", "observaciones",
        "claveEmpleado", "claveProveedor", "tipo_pedido", "total"
    )
    VALUES (
        p_nueva_clave, p_fecha_pedido, p_estado, p_observaciones,
        p_claveEmpleado, p_claveProveedor, p_tipo_pedido, p_total
    );

    RAISE NOTICE 'Transacción exitosa: Pedido % registrado correctamente.', p_nueva_clave;
END;
$proc$;

CREATE OR REPLACE PROCEDURE insertar_empleado(
    p_nombre           VARCHAR,
    p_apellido_paterno VARCHAR,
    p_apellido_materno VARCHAR,
    p_telefono         VARCHAR,
    p_curp             VARCHAR,
    INOUT p_nueva_clave VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_tel_limpio VARCHAR(15);
BEGIN
    -- 1. Limpieza inicial
    v_tel_limpio := REGEXP_REPLACE(p_telefono, '\D', '', 'g'); -- Quita todo lo que no sea número

    -- 2. VALIDACIONES DE VACÍOS
    IF NULLIF(TRIM(p_nombre), '') IS NULL OR 
       NULLIF(TRIM(p_apellido_paterno), '') IS NULL OR 
       NULLIF(v_tel_limpio, '') IS NULL OR 
       NULLIF(TRIM(p_curp), '') IS NULL THEN
        RAISE EXCEPTION 'Error: Nombre, Apellidos, Teléfono y CURP son obligatorios.';
    END IF;

    -- 3. VALIDACIÓN DE TELÉFONO (Exactamente 10 dígitos)
    IF LENGTH(v_tel_limpio) != 10 THEN
        RAISE EXCEPTION 'Error: El teléfono debe tener 10 dígitos (formato: 2711234567). Usted ingresó: %', v_tel_limpio;
    END IF;

    -- 4. VALIDACIÓN DE CURP (Regex)
    IF UPPER(TRIM(p_curp)) !~ '^[A-Z]{4}\d{6}[A-Z]{6}[A-Z0-9]{2}$' THEN
        RAISE EXCEPTION 'Error: El formato del CURP % es incorrecto.', p_curp;
    END IF;

    -- 5. Generar clave
    p_nueva_clave := generar_clave_empleado();

    -- 6. INSERCIÓN
    INSERT INTO "Empleados" (
        "claveEmpleado",
        "nombre", 
        "apellido_paterno", 
        "apellido_materno", 
        "telefono", 
        "curp", 
        "estado"
    )
    VALUES (
        p_nueva_clave,
        UPPER(TRIM(p_nombre)), 
        UPPER(TRIM(p_apellido_paterno)), 
        UPPER(TRIM(p_apellido_materno)), 
        v_tel_limpio, 
        UPPER(TRIM(p_curp)), 
        TRUE
    );

    RAISE NOTICE 'Empleado registrado con clave %.', p_nueva_clave;
END;
$$;

CREATE OR REPLACE PROCEDURE actualizar_empleado_seguro(
    p_claveEmpleado     VARCHAR(18),
    p_nombre           VARCHAR DEFAULT NULL,
    p_apellido_paterno VARCHAR DEFAULT NULL,
    p_apellido_materno VARCHAR DEFAULT NULL,
    p_telefono         VARCHAR DEFAULT NULL,
    p_estado           BOOLEAN DEFAULT NULL,
    p_curp             VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_tel_limpio VARCHAR(15);
BEGIN
    -- 1. Verificar existencia
    IF NOT EXISTS (SELECT 1 FROM "Empleados" WHERE "claveEmpleado" = p_claveEmpleado) THEN
        RAISE EXCEPTION 'Error: No se puede actualizar. El empleado con clave % no existe.', p_claveEmpleado;
    END IF;

    -- 2. Validación de CURP mejorada
    -- Usamos el operador ~ para Regex. 
    -- Agregamos ^ y $ para obligar a que toda la cadena cumpla el patrón.
    IF p_curp IS NOT NULL AND TRIM(p_curp) <> '' THEN
        IF UPPER(TRIM(p_curp)) !~ '^[A-Z]{4}[0-9]{6}[HM][A-Z]{5}[A-Z0-9][0-9]$' THEN
            RAISE EXCEPTION 'Error: El formato de la CURP % es inválido.', p_curp;
        END IF;
    END IF;

    -- 3. Limpieza y validación del teléfono
    IF p_telefono IS NOT NULL THEN
        v_tel_limpio := REGEXP_REPLACE(p_telefono, '\D', '', 'g');
        IF LENGTH(v_tel_limpio) != 10 THEN
            RAISE EXCEPTION 'Error: El formato de teléfono es incorrecto. Debe tener 10 dígitos.';
        END IF;
    END IF;

    -- 4. ACTUALIZACIÓN
    UPDATE "Empleados"
    SET "nombre" = COALESCE(UPPER(TRIM(p_nombre)), "nombre"),
        "apellido_paterno" = COALESCE(UPPER(TRIM(p_apellido_paterno)), "apellido_paterno"),
        "apellido_materno" = COALESCE(UPPER(TRIM(p_apellido_materno)), "apellido_materno"),
        "telefono" = COALESCE(v_tel_limpio, "telefono"),
        "estado" = COALESCE(p_estado, "estado"),
        "curp" = COALESCE(UPPER(TRIM(p_curp)), "curp") -- Ya lo habilité para que se guarde
    WHERE "claveEmpleado" = p_claveEmpleado;

    RAISE NOTICE 'Empleado % actualizado exitosamente.', p_claveEmpleado;
END;
$$;

CREATE OR REPLACE PROCEDURE validar_detalle_pedido(
    p_clavePedido     VARCHAR,
    p_claveProducto   VARCHAR,
    p_cantidad        NUMERIC,
    p_descripcion     VARCHAR,
    p_tipoDetalle     VARCHAR   -- Nuevo parámetro
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_tipoPedido       VARCHAR(20);
    v_tipoProducto     VARCHAR(20);
    v_claveProveedor   VARCHAR(18);
    v_proveedorPedido  VARCHAR(18);
    v_tipoStock        tipo_stock_enum;
    v_countProducto    INT;
BEGIN
    -- Validación: tipo_detalle válido
    IF p_tipoDetalle NOT IN ('Pedido','PromocionPagada','PromocionRegalada') THEN
        RAISE EXCEPTION 'Tipo de detalle inválido: %, solo se permiten Pedido, PromocionPagada o PromocionRegalada', p_tipoDetalle;
    END IF;

    -- Validación: existencia del pedido
    SELECT "tipo_pedido", "claveProveedor" INTO v_tipoPedido, v_proveedorPedido
    FROM "Pedidos"
    WHERE "clavePedido" = p_clavePedido;

    IF v_tipoPedido IS NULL THEN
        RAISE EXCEPTION 'El pedido % no existe', p_clavePedido;
    END IF;

    -- Validación: existencia del producto
    SELECT "tipo_producto", "claveProveedor" INTO v_tipoProducto, v_claveProveedor
    FROM "Productos"
    WHERE "claveProducto" = p_claveProducto;

    IF v_tipoProducto IS NULL THEN
        RAISE EXCEPTION 'El producto % no existe', p_claveProducto;
    END IF;

    -- Validación: productos individuales no permitidos
    IF v_tipoProducto = 'Individual' THEN
        RAISE EXCEPTION 'No se pueden registrar productos individuales en pedidos';
    END IF;

    -- Validación: tipo de producto debe coincidir con tipo de pedido
    IF v_tipoPedido <> v_tipoProducto THEN
        RAISE EXCEPTION 'El pedido % es de tipo %, pero el producto % es de tipo %',
            p_clavePedido, v_tipoPedido, p_claveProducto, v_tipoProducto;
    END IF;

    -- Validación: proveedor del producto debe coincidir con el proveedor del pedido
    IF v_proveedorPedido IS NULL THEN
        RAISE EXCEPTION 'El pedido % no tiene proveedor asignado', p_clavePedido;
    END IF;

    IF v_proveedorPedido <> v_claveProveedor THEN
        RAISE EXCEPTION 'El producto % pertenece al proveedor %, pero el pedido % está ligado al proveedor %',
            p_claveProducto, v_claveProveedor, p_clavePedido, v_proveedorPedido;
    END IF;

    -- Validación: evitar duplicados dentro del mismo pedido por tipo_detalle
    IF EXISTS (
        SELECT 1 FROM "DetallePedido"
        WHERE "clavePedido" = p_clavePedido
          AND "claveProducto" = p_claveProducto
          AND "tipo_detalle" = p_tipoDetalle
    ) THEN
        RAISE EXCEPTION 'El producto % con tipo % ya está registrado en el pedido %',
            p_claveProducto, p_tipoDetalle, p_clavePedido;
    END IF;

    -- Validación: máximo tres repeticiones del mismo producto en el pedido
    SELECT COUNT(*) INTO v_countProducto
    FROM "DetallePedido"
    WHERE "clavePedido" = p_clavePedido
      AND "claveProducto" = p_claveProducto;

    IF v_countProducto >= 3 THEN
        RAISE EXCEPTION 'El producto % ya alcanzó el máximo de 3 repeticiones en el pedido %',
            p_claveProducto, p_clavePedido;
    END IF;

    -- Validación: cantidad según unidad de medida
    SELECT um."tipoStock" INTO v_tipoStock
    FROM "Productos" p
    JOIN "UnidadMedidas" um ON p."claveUnidadMedida" = um."claveUnidad"
    WHERE p."claveProducto" = p_claveProducto;

    IF v_tipoStock IS NULL THEN
        RAISE EXCEPTION 'La unidad de medida asociada al producto % no existe o está inactiva', p_claveProducto;
    END IF;

    IF v_tipoStock = 'decimal' AND p_cantidad <= 0 THEN
        RAISE EXCEPTION 'Cantidad inválida: debe ser mayor a 0 en unidades decimales';
    ELSIF v_tipoStock = 'entero' AND (p_cantidad <= 0 OR p_cantidad <> ROUND(p_cantidad)) THEN
        RAISE EXCEPTION 'Cantidad inválida: las unidades enteras deben ser números positivos sin decimales';
    END IF;

    -- Si pasa todas las validaciones, insertar el detalle
    INSERT INTO "DetallePedido" ("clavePedido", "claveProducto", "cantidad", "descripcion", "tipo_detalle")
    VALUES (p_clavePedido, p_claveProducto, p_cantidad, p_descripcion, p_tipoDetalle);

END;
$$;


CREATE OR REPLACE PROCEDURE insertar_entrega(
    p_total         DOUBLE PRECISION,
    p_descripcion   VARCHAR(255),
    p_tipo_entrega  VARCHAR(100),
    p_clavePedido   VARCHAR(18)
)
LANGUAGE plpgsql
AS $proc$
DECLARE
    v_pedido       VARCHAR(18);
    v_tipoPedido   tipo_pedido_enum;
    v_totalPedido  NUMERIC;
BEGIN
    -- 1. Validaciones iniciales (NULLs y montos)
    IF p_total IS NULL OR p_descripcion IS NULL 
       OR p_tipo_entrega IS NULL OR p_clavePedido IS NULL
       OR p_descripcion = '' OR p_tipo_entrega = '' OR p_clavePedido = '' THEN
        RAISE EXCEPTION 'Error: Ningún parámetro puede ser NULL o vacío';
    END IF;

    IF p_total <= 0 THEN
        RAISE EXCEPTION 'Error: El total de la entrega debe ser mayor a 0';
    END IF;

    -- 2. Validar existencia del pedido (CON COMILLAS)
    SELECT "clavePedido", "tipo_pedido", "total" INTO v_pedido, v_tipoPedido, v_totalPedido
    FROM "Pedidos" -- <--- AQUÍ LAS COMILLAS
    WHERE "clavePedido" = p_clavePedido;

    IF v_pedido IS NULL THEN
        RAISE EXCEPTION 'Error: El pedido % no existe', p_clavePedido;
    END IF;

    -- 3. Validar si ya existe una entrega (CON COMILLAS)
    IF EXISTS (SELECT 1 FROM "Entregas" WHERE "clavePedido" = p_clavePedido) THEN
        RAISE EXCEPTION 'Error: El pedido % ya tiene una entrega registrada', p_clavePedido;
    END IF;

    -- 4. Validar consistencia de montos
    IF p_total <> v_totalPedido THEN
        RAISE EXCEPTION 'Error: El total de la entrega (%) no coincide con el total del pedido (%)',
            p_total, v_totalPedido;
    END IF;

    -- 5. Insertar (CON COMILLAS EN TABLA Y COLUMNAS SI ES NECESARIO)
    INSERT INTO "Entregas" (
        "claveEntrega", "fecha_entrega", "estado", "total", "descripcion", "tipo_entrega", "clavePedido"
    )
    VALUES (
        generar_clave_entrega(), NOW(), 'Incompleta', p_total, p_descripcion, p_tipo_entrega, p_clavePedido
    );
END;
$proc$;

SELECT*FROM "EquivalenciasUnidad"

SELECT*FROM "Entregas"


CREATE OR REPLACE PROCEDURE "insertar_unidad_compra"(
    p_nombre_unidad VARCHAR,
    p_abreviatura   VARCHAR,
    p_tipo_stock    VARCHAR,
    p_estado        BOOLEAN DEFAULT TRUE,
    INOUT p_nueva_clave VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_nombre_norm VARCHAR;
    v_abrev_norm  VARCHAR;
BEGIN
    -- 1. NORMALIZACIÓN (INITCAP para que coincida con tus ENUMs 'Kilogramo', 'Pieza', etc.)
    v_nombre_norm := INITCAP(TRIM(p_nombre_unidad));
    v_abrev_norm  := LOWER(TRIM(p_abreviatura));

    -- 2. CANDADO: EVITAR NULLS Y VACÍOS
    IF NULLIF(v_nombre_norm, '') IS NULL OR NULLIF(v_abrev_norm, '') IS NULL THEN
        RAISE EXCEPTION 'Operación cancelada: El nombre y la abreviatura son obligatorios.'
        USING ERRCODE = 'P0001';
    END IF;

    -- 3. VALIDACIÓN DE PERTENENCIA AL CATÁLOGO (Lo que me pediste no olvidar)
    IF v_nombre_norm NOT IN ('Kilogramo', 'Pieza', 'Paquete', 'Caja', 'Costal', 'Pelota', 'Gramo') THEN
        RAISE EXCEPTION 'Error: El nombre "%" no es válido para el catálogo de compras.', p_nombre_unidad
        USING ERRCODE = 'P0001';
    END IF;

    -- 4. VALIDACIÓN DE CORRESPONDENCIA (Inicial con su cosa)
    IF NOT (
        (v_nombre_norm = 'Kilogramo' AND v_abrev_norm = 'kg') OR
        (v_nombre_norm = 'Pieza'     AND v_abrev_norm = 'pz') OR
        (v_nombre_norm = 'Paquete'   AND v_abrev_norm = 'paq') OR
        (v_nombre_norm = 'Caja'      AND v_abrev_norm = 'cj') OR
        (v_nombre_norm = 'Costal'    AND v_abrev_norm = 'cs') OR
        (v_nombre_norm = 'Pelota'    AND v_abrev_norm = 'plt') OR
        (v_nombre_norm = 'Gramo'     AND v_abrev_norm = 'g')
    ) THEN
        RAISE EXCEPTION 'Error de concordancia: La unidad "%" no corresponde con la abreviatura "%".', 
            p_nombre_unidad, p_abreviatura
        USING ERRCODE = 'P0001';
    END IF;

    -- 5. VALIDACIÓN DE DUPLICADOS (Evitar redundancia)
    IF EXISTS (
        SELECT 1 FROM "UnidadCompras" 
        WHERE "nombre_unidad" = v_nombre_norm::"tipo_unidad_nuevo"
           OR "abreviatura" = v_abrev_norm::"abreviatura_unidad_nuevo"
    ) THEN
        RAISE EXCEPTION 'Conflicto: La unidad de compra "%" o su abreviatura ya existen.', v_nombre_norm
        USING ERRCODE = 'P0003';
    END IF;

    -- 6. VALIDACIÓN DE TIPO DE VALOR/STOCK
    IF LOWER(TRIM(p_tipo_stock)) NOT IN ('entero', 'decimal') THEN
        RAISE EXCEPTION 'Error: El tipo de stock "%" no es válido.', p_tipo_stock
        USING ERRCODE = 'P0001';
    END IF;

    -- 7. GENERACIÓN DE CLAVE E INSERCIÓN
    p_nueva_clave := "generar_clave_unidadCompra"();

    INSERT INTO "UnidadCompras" (
        "claveUnidadCompra", 
        "nombre_unidad", 
        "abreviatura", 
        "tipo_stock", 
        "estado"
    )
    VALUES (
        p_nueva_clave, 
        v_nombre_norm::"tipo_unidad_nuevo", 
        v_abrev_norm::"abreviatura_unidad_nuevo", 
        LOWER(TRIM(p_tipo_stock))::"tipo_valor_enum", 
        COALESCE(p_estado, TRUE)
    );

    RAISE NOTICE 'Unidad de Compra registrada: %', p_nueva_clave;
END;
$$;




SELECT*FROM  "DetallePedido"


CREATE TYPE tipo_pedido_enum AS ENUM ('Empresa', 'Independiente');



CREATE OR REPLACE FUNCTION generar_codigo_barras_interno()
RETURNS VARCHAR(13) 
LANGUAGE plpgsql AS $$
DECLARE
    v_base VARCHAR(12);
    v_sum_par INTEGER := 0;
    v_sum_impar INTEGER := 0;
    v_check_digit INTEGER;
    v_secuencia TEXT;
BEGIN
    -- 1. Generamos solo 9 dígitos correlativos para que con el '777' sumen 12
    SELECT LPAD((COUNT(*) + 1)::TEXT, 9, '0') INTO v_secuencia FROM Productos;
    v_base := '777' || v_secuencia; -- Ejemplo: 777000000001

    -- 2. Cálculo del Dígito de Control EAN-13
    -- Sumar dígitos en posiciones impares y pares
    FOR i IN 1..12 LOOP
        IF i % 2 = 0 THEN
            v_sum_par := v_sum_par + CAST(SUBSTRING(v_base, i, 1) AS INTEGER);
        ELSE
            v_sum_impar := v_sum_impar + CAST(SUBSTRING(v_base, i, 1) AS INTEGER);
        END IF;
    END LOOP;

    -- La fórmula EAN-13: (Suma pares * 3) + Suma impares
    v_check_digit := (10 - ((v_sum_par * 3) + v_sum_impar) % 10) % 10;

    -- 3. Retornamos los 12 dígitos + el dígito verificador calculado
    RETURN v_base || v_check_digit::TEXT;
END;
$$;


CREATE TRIGGER trg_productos_limpieza_datos
BEFORE INSERT ON "Productos"
FOR EACH ROW
EXECUTE FUNCTION funcion_trigger_codigo_barras();


ALTER TABLE "UnidadCompras" ALTER COLUMN tipo_stock TYPE tipo_unidad_nuevo 
USING tipo_stock::text::tipo_unidad_nuevo;





SELECT*FROM "Categorias"
SELECT*FROM "UnidadMedidas"
SELECT*FROM "Productos"
SELECT*FROM  "ProductoProveedor"

CREATE OR REPLACE FUNCTION validar_producto_proveedor()
RETURNS TRIGGER AS $$
BEGIN
    -- Usamos comillas dobles en las columnas del alias 'p' 
    -- y también en el objeto 'NEW' para asegurar el match
    IF NOT EXISTS (
        SELECT 1
        FROM "Productos" p
        WHERE p."claveProducto" = NEW."claveProducto"
          AND p."claveProveedor" = NEW."claveProveedor"
    ) THEN
        RAISE EXCEPTION 'El proveedor % no está autorizado para el producto %',
            NEW."claveProveedor", NEW."claveProducto";
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;
-- Asociamos el trigger a la tabla ProductoProveedor
CREATE TRIGGER trg_validar_producto_proveedor
BEFORE INSERT OR UPDATE ON "ProductoProveedor"
FOR EACH ROW
EXECUTE FUNCTION validar_producto_proveedor();


CREATE OR REPLACE FUNCTION generar_clave_categoria()
RETURNS VARCHAR AS $$
DECLARE
    claveCategoria VARCHAR(18);
BEGIN

    claveCategoria := 'CATE-' || LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN claveCategoria;
END;
$$ LANGUAGE plpgsql;


--FUNCIÓN PARA GENERAR CLAVE PROVEEDOR--

CREATE OR REPLACE FUNCTION generar_clave_proveedor()
RETURNS VARCHAR AS $$
DECLARE
    claveProveedor VARCHAR(18);
BEGIN

    claveProveedor := 'PROV-' || LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN claveProveedor;
END;
$$ LANGUAGE plpgsql;


--FUNCIÓN PARA GENERAR CLAVE UNIDAD MEDIDA--

CREATE OR REPLACE FUNCTION generar_clave_unidad()
RETURNS VARCHAR AS $$
DECLARE
    claveUnidad VARCHAR(18);
BEGIN

    claveUnidad := 'UNIM-' || LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN claveUnidad;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION generar_clave_pedido()
RETURNS VARCHAR AS $$
DECLARE
    clavePedido VARCHAR(18);
BEGIN

    clavePedido := 'PED-' || LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN clavePedido;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION generar_clave_empleado()
RETURNS VARCHAR AS $$
DECLARE
    claveEmpleado VARCHAR(18);
BEGIN

    claveEmpleado := 'EMP-' || LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN claveEmpleado;
END;
$$ LANGUAGE plpgsql;




SELECT table_name FROM information_schema.tables WHERE table_name ILIKE 'productos';
--GENERAR CLAVE PRODUCTO---
CREATE OR REPLACE FUNCTION generar_clave_producto()
RETURNS VARCHAR AS $$
DECLARE
    claveProducto VARCHAR(18);
BEGIN

    claveProducto := 'PROD-' || LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN claveProducto;
END;
$$ LANGUAGE plpgsql;


CREATE OR REPLACE FUNCTION generar_clave_unidad_venta()
RETURNS VARCHAR AS $$
DECLARE
    claveUnidadVenta VARCHAR(18);
BEGIN

    claveUnidadVenta := 'UNIV-'|| LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN claveUnidadVenta;
END;
$$ LANGUAGE plpgsql;


CREATE OR REPLACE FUNCTION generar_clave_entrega()
RETURNS VARCHAR AS $$
DECLARE
    claveEntrega VARCHAR(18);
BEGIN

    claveEntrega := 'ENT-' || LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN claveEntrega;
END;
$$ LANGUAGE plpgsql;

-- Cambiamos el tipo de la columna usando una conversión explícita (USING)
ALTER TABLE "UnidadCompras" 
ALTER COLUMN "tipo_stock" 
TYPE "tipo_unidad_nuevo" 
USING ("tipo_stock"::text::"tipo_unidad_nuevo");


CREATE OR REPLACE FUNCTION generar_clave_unidadCompra()
RETURNS VARCHAR AS $$
DECLARE
    claveUnidadCompra VARCHAR(18);
BEGIN

    claveUnidadCompra := 'UCOM-'|| LPAD(TRUNC(RANDOM() * 10000000000000)::TEXT, 13, '0');
    RETURN claveUnidadCompra;
END;
$$ LANGUAGE plpgsql;


CREATE TYPE nombre_unidad_enum AS ENUM (
    'KILOGRAMOS',
    'PIEZAS',
    'PAQUETES',
	'GRAMOS'
);

-- ENUM para abreviaturas
CREATE TYPE abreviatura_unidad_enum AS ENUM (
    'kg',
    'pz',
    'paq'
	'g'
);

CREATE TYPE tipo_stock_enum AS ENUM ('entero', 'decimal');


CREATE TYPE nombre_unidad_venta_enum AS ENUM (
    'KILOGRAMOS',
    'GRAMOS',
    'PAQUETES',
    'PIEZAS',
    'CAJAS',
	'COSTAL',
	'PELOTA'
);

ALTER TYPE nombre_unidad_venta_enum ADD VALUE 'COSTAL';
ALTER TYPE nombre_unidad_venta_enum ADD VALUE 'PELOTA';

-- ENUM para abreviaturas
CREATE TYPE abreviatura_unidad_venta_enum AS ENUM (
    'kg',
    'g',
    'paq',
    'pz',
	'Caj',
	'Cos',
	'Pel'
	);
	
	CREATE TYPE tipo_valor_enum AS ENUM ('entero', 'decimal');
	
	
	CREATE TYPE tipo_unidad_nuevo AS ENUM (
    'Kilogramo',
    'Pieza',
    'Paquete',
    'Caja',
    'Costal',
    'Pelota',
	'Gramo'
);

CREATE TYPE abreviatura_unidad_nuevo AS ENUM (
    'kg',
    'pz',
    'paq',
    'cj',
    'cs',
    'plt',
	'g'
);


SELECT*FROM "Productos"




ALTER TABLE "UnidadCompras" ALTER COLUMN tipo_stock TYPE tipo_unidad_nuevo 
USING tipo_stock::text::tipo_unidad_nuevo;

/* Procedure compras */
CREATE OR REPLACE PROCEDURE registrar_compra(
    p_tipo_compra          VARCHAR,
    p_total                NUMERIC(10,2),
    p_forma_pago           VARCHAR,
    p_claveEmpleado        VARCHAR(18),
    p_folio                VARCHAR DEFAULT NULL,
    p_factura_proveedor    VARCHAR DEFAULT NULL,
    p_referencia_pago      VARCHAR DEFAULT NULL,
    p_documento_referencia VARCHAR DEFAULT NULL,
    p_origen               VARCHAR DEFAULT NULL,
    p_claveEntrega         VARCHAR DEFAULT NULL,
    p_estado_cumplimiento  VARCHAR DEFAULT NULL,
    p_estado_operativo     VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_claveCompra    VARCHAR(18);
    v_existeEntrega  BOOLEAN;
    v_tipoPedido     VARCHAR(20);
    v_totalPedido    NUMERIC(10,2);
    v_estadoEmpleado BOOLEAN;
BEGIN

    -- 1. Validar que el empleado exista y obtener su estado
    SELECT "estado" INTO v_estadoEmpleado 
      FROM "Empleados" 
     WHERE "claveEmpleado" = p_claveEmpleado;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El empleado % no existe en el sistema', p_claveEmpleado;
    END IF;

    -- 2. NUEVA VALIDACIÓN: Verificar si el empleado está activo
    IF v_estadoEmpleado = FALSE THEN
        RAISE EXCEPTION 'El empleado % está DESACTIVADO y no puede realizar operaciones de compra', p_claveEmpleado;
    END IF;

    -- 3. Validar que el empleado tenga rol activo con permisos
    IF NOT EXISTS (
        SELECT 1
          FROM "EmpleadoRol" er
          JOIN "Roles" r ON r."claveRol" = er."claveRol"
         WHERE er."claveEmpleado" = p_claveEmpleado
           AND er."fecha_fin" IS NULL
           AND r."nombre" IN ('Administrador', 'Empleado-Tienda')
    ) THEN
        RAISE EXCEPTION 'El empleado % no tiene permisos para generar compras, se requiere rol Administrador o Empleado-Tienda',
            p_claveEmpleado;
    END IF;

    -- Validar tipo de compra
    IF p_tipo_compra NOT IN ('Pedido', 'Directa') THEN
        RAISE EXCEPTION 'Tipo de compra inválido: %, debe ser Pedido o Directa', p_tipo_compra;
    END IF;

    -- Validar que el total sea mayor a cero
    IF p_total <= 0 THEN
        RAISE EXCEPTION 'El total de la compra debe ser mayor a cero';
    END IF;

    -- Generar clave de compra
    v_claveCompra := generar_clave_compra();

    -- Insertar en Compras
    INSERT INTO "Compras" (
        "ClaveCompra", "tipo_compra", "total", "forma_pago", "ClaveEmpleado"
    ) VALUES (
        v_claveCompra, p_tipo_compra, p_total, p_forma_pago, p_claveEmpleado
    );

    -- ================================================================
    -- RAMA: Pedido
    -- ================================================================
    IF p_tipo_compra = 'Pedido' THEN

        -- Estados iniciales obligatorios
        IF p_estado_cumplimiento IS NULL OR p_estado_operativo IS NULL THEN
            RAISE EXCEPTION 'Debe especificar estado_cumplimiento y estado_operativo al registrar un Pedido';
        END IF;

        IF p_estado_cumplimiento <> 'Incompleto' OR p_estado_operativo <> 'Abierta' THEN
            RAISE EXCEPTION 'En compras de tipo Pedido los estados iniciales obligatorios son Incompleto y Abierta';
        END IF;

        -- Campos exclusivos de Directa deben ser NULL
        IF p_origen IS NOT NULL OR p_referencia_pago IS NOT NULL OR p_documento_referencia IS NOT NULL THEN
            RAISE EXCEPTION 'En compras de tipo Pedido, origen, referencia_pago y documento_referencia deben ser NULL';
        END IF;

        -- Entrega obligatoria
        IF p_claveEntrega IS NULL OR TRIM(p_claveEntrega) = '' THEN
            RAISE EXCEPTION 'Debe especificar una entrega válida al registrar una compra de tipo Pedido';
        END IF;

        -- Validar que la entrega exista
        SELECT EXISTS (
            SELECT 1 FROM "Entregas" WHERE "claveEntrega" = p_claveEntrega
        ) INTO v_existeEntrega;

        IF NOT v_existeEntrega THEN
            RAISE EXCEPTION 'La entrega % no existe en el sistema', p_claveEntrega;
        END IF;

        -- Obtener tipo de pedido y total desde Pedidos
        SELECT p."tipo_pedido", p."total"
          INTO v_tipoPedido, v_totalPedido
          FROM "Pedidos" p
          JOIN "Entregas" e ON e."clavePedido" = p."clavePedido"
         WHERE e."claveEntrega" = p_claveEntrega;

        -- Validar que el total coincida con el del pedido
        IF p_total <> v_totalPedido THEN
            RAISE EXCEPTION 'El total de la compra (%) no coincide con el total del pedido (%)',
                p_total, v_totalPedido;
        END IF;

        -- Validaciones según tipo de pedido
        IF v_tipoPedido = 'Empresa' THEN
            IF p_folio IS NULL OR TRIM(p_folio) = '' OR 
               p_factura_proveedor IS NULL OR TRIM(p_factura_proveedor) = '' THEN
                RAISE EXCEPTION 'Error: El Folio y la Factura son obligatorios. No se permiten campos vacíos para empresas.';
            END IF;
        ELSIF v_tipoPedido = 'Independiente' THEN
            IF p_folio IS NULL OR TRIM(p_folio) = '' THEN
                p_folio := 'No tiene';
            END IF;
            IF p_factura_proveedor IS NULL OR TRIM(p_factura_proveedor) = '' THEN
                p_factura_proveedor := 'No tiene';
            END IF;
        ELSE
            RAISE EXCEPTION 'Tipo de pedido inválido en la entidad Pedidos: %', v_tipoPedido;
        END IF;

        -- Insertar en CompraPedido
        INSERT INTO "CompraPedido" (
            "claveCompra", "folio", "factura_proveedor", "claveEntrega",
            "estado_cumplimiento", "estado_operativo"
        ) VALUES (
            v_claveCompra, p_folio, p_factura_proveedor, p_claveEntrega,
            p_estado_cumplimiento, p_estado_operativo
        );

    -- ================================================================
    -- RAMA: Directa
    -- ================================================================
    ELSIF p_tipo_compra = 'Directa' THEN

        -- Campos exclusivos de Pedido deben ser NULL
        IF p_claveEntrega IS NOT NULL THEN
            RAISE EXCEPTION 'Las compras directas no pueden tener entrega asociada';
        END IF;

        IF p_folio IS NOT NULL OR p_factura_proveedor IS NOT NULL THEN
            RAISE EXCEPTION 'Folio y factura proveedor deben ser NULL en compras directas';
        END IF;

        IF p_estado_cumplimiento IS NOT NULL OR p_estado_operativo IS NOT NULL THEN
            RAISE EXCEPTION 'En compras directas no se usan estado_cumplimiento ni estado_operativo';
        END IF;

        -- Origen obligatorio
        IF p_origen IS NULL THEN
            RAISE EXCEPTION 'El campo origen es obligatorio en compras directas';
        END IF;

        -- Validaciones según origen
        IF p_origen = 'Centro Comercial' THEN
            IF p_referencia_pago IS NULL OR TRIM(p_referencia_pago) = '' OR 
               p_documento_referencia IS NULL OR TRIM(p_documento_referencia) = '' THEN
                RAISE EXCEPTION 'Error: Referencia de pago y documento de referencia son obligatorios para Centro Comercial.';
            END IF;
        ELSIF p_origen = 'Mercado' THEN
            NULL;
        ELSE
            RAISE EXCEPTION 'Origen inválido: %, debe ser Mercado o Centro Comercial', p_origen;
        END IF;

        -- Insertar en compradirecta
        INSERT INTO "compradirecta" (
            "claveCompra", "referencia_pago", "documento_referencia", "origen", "estado"
        ) VALUES (
            v_claveCompra, p_referencia_pago, p_documento_referencia, p_origen, 'Abierta'
        );

    END IF;

END;
$$;


/* Procedure detalle entregas */
CREATE OR REPLACE PROCEDURE insertar_detalle_entrega(
    p_claveentrega      VARCHAR(18),
    p_claveproveedor    VARCHAR(18),
    p_claveproducto     VARCHAR(18),
    p_cantidad          NUMERIC,
    p_preciounitario    DOUBLE PRECISION,
    p_observaciones     VARCHAR(100),
    p_clavecompra       VARCHAR(18),
    p_claveunidadcompra VARCHAR(18),
    p_tipo_detalle      VARCHAR(20)
)
LANGUAGE plpgsql
AS $proc$
DECLARE
    v_tipoProducto          VARCHAR(20);
    v_cantidadPedida        NUMERIC;
    v_claveEntregaCompra    VARCHAR(18);
    v_proveedorPedido       VARCHAR(18);
    v_factor                NUMERIC;
    v_cantidad_equivalente  NUMERIC;
    v_precio_normalizado    DOUBLE PRECISION;
    v_totalCompra           NUMERIC(10,2);
    v_totalEntregaSinExtras NUMERIC(10,2);
    extra_flag              BOOLEAN; 
BEGIN
    -- 1. VALIDACIÓN DE NULOS (CAMPOS OBLIGATORIOS)
    IF p_claveentrega IS NULL OR p_claveproveedor IS NULL OR p_claveproducto IS NULL
       OR p_cantidad IS NULL OR p_preciounitario IS NULL OR p_clavecompra IS NULL 
       OR p_claveunidadcompra IS NULL OR p_tipo_detalle IS NULL THEN
        RAISE EXCEPTION 'Error: Ningún parámetro esencial puede ser NULL';
    END IF;

    -- 2. VALIDACIÓN DE EXISTENCIA FÍSICA (TABLAS MAESTRAS)
    -- ¿Existe la Entrega?
    IF NOT EXISTS (SELECT 1 FROM "Entregas" WHERE "claveEntrega" = p_claveentrega) THEN
        RAISE EXCEPTION 'Error: La entrega % no existe.', p_claveentrega;
    END IF;

    -- ¿Existe el Proveedor?
    IF NOT EXISTS (SELECT 1 FROM "Proveedores" WHERE "claveProveedor" = p_claveproveedor) THEN
        RAISE EXCEPTION 'Error: El proveedor % no existe.', p_claveproveedor;
    END IF;

    -- ¿Existe el Producto?
    SELECT "tipo_producto" INTO v_tipoProducto FROM "Productos" WHERE "claveProducto" = p_claveproducto;
    IF v_tipoProducto IS NULL THEN 
        RAISE EXCEPTION 'Error: El producto % no existe.', p_claveproducto; 
    END IF;

    -- ¿Existe la Compra?
    IF NOT EXISTS (SELECT 1 FROM "Compras" WHERE "claveCompra" = p_clavecompra) THEN
        RAISE EXCEPTION 'Error: La compra % no existe.', p_clavecompra;
    END IF;

    -- 3. VALIDACIÓN DE PROVEEDOR TITULAR DEL PEDIDO
    SELECT p."claveProveedor" INTO v_proveedorPedido
      FROM "Pedidos" p
      JOIN "Entregas" e ON e."clavePedido" = p."clavePedido"
     WHERE e."claveEntrega" = p_claveentrega;

    IF v_proveedorPedido IS NULL THEN
        RAISE EXCEPTION 'Error: No se encontró un pedido asociado a la entrega %', p_claveentrega;
    END IF;

    IF p_claveproveedor <> v_proveedorPedido THEN
        RAISE EXCEPTION 'Error de Seguridad: El proveedor % no es el titular del pedido original.', p_claveproveedor;
    END IF;

    -- 4. VALIDAR RELACIÓN PRODUCTO-PROVEEDOR (CATÁLOGO)
    IF NOT EXISTS (
        SELECT 1 FROM "ProductoProveedor" 
        WHERE TRIM("claveProveedor") = TRIM(p_claveproveedor) 
          AND TRIM("claveProducto") = TRIM(p_claveproducto)
    ) THEN
        RAISE EXCEPTION 'Error: El proveedor % no está autorizado para surtir el producto %', p_claveproveedor, p_claveproducto;
    END IF;

    -- 5. VALIDAR REGLAS DE PRECIO SEGÚN TIPO
    IF p_tipo_detalle = 'PromocionRegalada' AND p_preciounitario <> 0 THEN
        RAISE EXCEPTION 'Error: Las promociones de regalo deben tener precio unitario 0';
    END IF;

    IF p_tipo_detalle IN ('Pedido','PromocionPagada') AND p_preciounitario <= 0 THEN
        RAISE EXCEPTION 'Error: El precio unitario debe ser mayor a 0';
    END IF;

    -- 6. VALIDAR VÍNCULO COMPRA-ENTREGA (Bloqueo si no es CompraPedido)
    IF NOT EXISTS (SELECT 1 FROM "CompraPedido" WHERE "claveCompra" = p_clavecompra) THEN
        RAISE EXCEPTION 'Error: La compra % es de tipo DIRECTA. Esta función solo permite Compras de tipo PEDIDO.', p_clavecompra;
    END IF;

    SELECT cp."claveEntrega" INTO v_claveEntregaCompra
      FROM "CompraPedido" cp WHERE cp."claveCompra" = p_clavecompra;

    IF v_claveEntregaCompra IS NULL OR v_claveEntregaCompra <> p_claveentrega THEN
        RAISE EXCEPTION 'Error: La compra % no pertenece a la entrega %', p_clavecompra, p_claveentrega;
    END IF;

    -- 7. OBTENER FACTOR Y NORMALIZAR
    SELECT eu."factor_conversion" INTO v_factor 
      FROM "EquivalenciasUnidad" eu
     WHERE TRIM(eu."claveProducto") = TRIM(p_claveproducto) 
       AND TRIM(eu."claveUnidadCompra") = TRIM(p_claveunidadcompra);

    IF v_factor IS NULL THEN
        RAISE EXCEPTION 'Error: No existe factor de conversión para producto % y unidad %', p_claveproducto, p_claveunidadcompra;
    END IF;

    v_cantidad_equivalente := p_cantidad * v_factor;
    v_precio_normalizado   := p_preciounitario / v_factor;

    -- Bloqueo de productos individuales
    IF v_tipoProducto = 'Individual' THEN 
        RAISE EXCEPTION 'Error: No se pueden agregar productos individuales directamente.'; 
    END IF;

    -- 8. LÓGICA DE CONTROL DE ASIENTOS (ESPEJO -> EXTRA)
    SELECT dp."cantidad" INTO v_cantidadPedida
      FROM "DetallePedido" dp
      JOIN "Entregas" e ON e."clavePedido" = dp."clavePedido"
     WHERE e."claveEntrega" = p_claveentrega
       AND dp."claveProducto" = p_claveproducto
       AND dp."tipo_detalle" = p_tipo_detalle;

    -- CARRIL A: PROMOCIONES
    IF p_tipo_detalle IN ('PromocionPagada', 'PromocionRegalada') THEN
        IF v_cantidadPedida IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM "DetalleEntrega" 
            WHERE "claveEntrega" = p_claveentrega AND "claveProducto" = p_claveproducto 
              AND "tipo_detalle" = p_tipo_detalle AND "extra" = FALSE
        ) THEN
            extra_flag := FALSE;
            IF ABS(v_cantidad_equivalente - v_cantidadPedida) > 0.0001 THEN
                RAISE EXCEPTION 'Error de Espejo: La cantidad de promo no coincide con el pedido.';
            END IF;
        ELSE
            IF EXISTS (
                SELECT 1 FROM "DetalleEntrega" 
                WHERE "claveEntrega" = p_claveentrega AND "claveProducto" = p_claveproducto 
                  AND "tipo_detalle" = p_tipo_detalle AND "extra" = TRUE
            ) THEN
                RAISE EXCEPTION 'Error: Ya existe un registro extra de esta promoción.';
            END IF;
            extra_flag := TRUE;
        END IF;

    -- CARRIL B: TIPO PEDIDO
    ELSIF p_tipo_detalle = 'Pedido' THEN
        IF v_cantidadPedida IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM "DetalleEntrega" 
            WHERE "claveEntrega" = p_claveentrega AND "claveProducto" = p_claveproducto 
              AND "tipo_detalle" = 'Pedido' AND "extra" = FALSE
        ) THEN
            extra_flag := FALSE;
            IF ABS(v_cantidad_equivalente - v_cantidadPedida) > 0.0001 THEN
                RAISE EXCEPTION 'Error: Cantidad de pedido no coincide con la original.';
            END IF;
        ELSE
            RAISE EXCEPTION 'Error: El Pedido ya existe o no está en la orden original.';
        END IF;
    ELSE
        RAISE EXCEPTION 'Error: Tipo de detalle % no reconocido.', p_tipo_detalle;
    END IF;

    -- 9. VALIDAR LÍMITE DE TOTAL DE COMPRA
    SELECT c."total" INTO v_totalCompra FROM "Compras" c
      JOIN "CompraPedido" cp ON cp."claveCompra" = c."claveCompra"
     WHERE cp."claveEntrega" = p_claveentrega;

    SELECT COALESCE(SUM("subtotal"), 0) INTO v_totalEntregaSinExtras
      FROM "DetalleEntrega" WHERE "claveEntrega" = p_claveentrega AND "extra" = FALSE;

    IF (v_totalEntregaSinExtras + (v_cantidad_equivalente * v_precio_normalizado)) > v_totalCompra THEN
        RAISE EXCEPTION 'Error: El subtotal acumulado superaría el total autorizado en la compra.';
    END IF;

    -- 10. INSERCIÓN FINAL
    INSERT INTO "DetalleEntrega" (
        "claveEntrega", "claveProveedor", "claveProducto", "claveCompra",
        "claveUnidadCompra", "cantidad", "precioUnitario", "subtotal",
        "observaciones", "tipo_detalle", "extra"
    )
    VALUES (
        p_claveentrega, p_claveproveedor, p_claveproducto, p_clavecompra,
        p_claveunidadcompra, v_cantidad_equivalente, v_precio_normalizado,   
        (v_cantidad_equivalente * v_precio_normalizado),
        TRIM(COALESCE(p_observaciones, '')), p_tipo_detalle, extra_flag
    );

END;
$proc$;




ALTER TABLE "UnidadCompras" ALTER COLUMN tipo_stock TYPE tipo_unidad_nuevo 
USING tipo_stock::text::tipo_unidad_nuevo;



CALL insertar_empleado(
    p_nombre           => 'Juan',
    p_apellido_paterno => 'García',
    p_apellido_materno => 'López',
    p_telefono         => '2711234567',
    p_curp             => 'GALJ900101HVZRPN01',
    p_nueva_clave      => NULL
);


CALL insertar_proveedor(
    p_direccion      => 'Av. Reforma 123, CDMX',
    p_tipo_proveedor => 'EMPRESA',
    p_telefono       => '5512345678',
    p_razonSocial    => 'Distribuidora El Sol SA de CV',
    p_rfc            => 'DES900101ABC',
    p_nombre         => NULL,
    p_apellidoPaterno => NULL,
    p_apellidoMaterno => NULL,
    p_tipoServicio   => NULL,
    p_estado         => TRUE,
    p_nueva_clave    => NULL
);

CALL insertar_proveedor(
    p_direccion       => 'Calle Juárez 45, Oaxaca',
    p_tipo_proveedor  => 'INDEPENDIENTE',
    p_telefono        => '9511234567',
    p_razonSocial     => NULL,
    p_rfc             => NULL,
    p_nombre          => 'Carlos',
    p_apellidoPaterno => 'Hernández',
    p_apellidoMaterno => 'Ruiz',
    p_tipoServicio    => 'Distribución',
    p_estado          => TRUE,
    p_nueva_clave     => NULL
);

SELECT * FROM "Productos";

SELECT * FROM "Categorias";

SELECT * FROM "Proveedores"

SELECT * FROM "UnidadVentas"
SELECT * FROM "UnidadMedidas"


CALL insertar_categoria(
    'Lácteos',
    'Productos derivados de la leche',
    NULL
);

CALL insertar_unidad_medida(
    'PIEZAS', 'pz', 'entero', TRUE, NULL
);


CALL insertar_unidad_venta(
    'PIEZAS', 'pz', 'entero', TRUE, NULL
);


CALL insertar_proveedor(
    'Av. Reforma 123, CDMX',  -- dirección
    'EMPRESA',                 -- tipo
    '2711234567',             -- teléfono
    'Distribuidora SA de CV', -- razón social
    'DIS123456ABC',           -- RFC
    NULL, NULL, NULL, NULL,   -- campos de independiente
    TRUE,                     -- estado
    NULL                      -- clave de salida
);


SELECT prosrc FROM pg_proc WHERE proname = 'actualizar_Productos'

SELECT prosrc FROM pg_proc WHERE proname = 'actualizar_producto';


ALTER TABLE "UnidadCompras" ALTER COLUMN tipo_stock TYPE tipo_unidad_nuevo 
USING tipo_stock::text::tipo_unidad_nuevo;

/* Procedure compras */
CREATE OR REPLACE PROCEDURE registrar_compra(
    p_tipo_compra          VARCHAR,
    p_total                NUMERIC(10,2),
    p_forma_pago           VARCHAR,
    p_claveEmpleado        VARCHAR(18),
    p_folio                VARCHAR DEFAULT NULL,
    p_factura_proveedor    VARCHAR DEFAULT NULL,
    p_referencia_pago      VARCHAR DEFAULT NULL,
    p_documento_referencia VARCHAR DEFAULT NULL,
    p_origen               VARCHAR DEFAULT NULL,
    p_claveEntrega         VARCHAR DEFAULT NULL,
    p_estado_cumplimiento  VARCHAR DEFAULT NULL,
    p_estado_operativo     VARCHAR DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_claveCompra    VARCHAR(18);
    v_existeEntrega  BOOLEAN;
    v_tipoPedido     VARCHAR(20);
    v_totalPedido    NUMERIC(10,2);
    v_estadoEmpleado BOOLEAN;
BEGIN

    -- 1. Validar que el empleado exista y obtener su estado
    SELECT "estado" INTO v_estadoEmpleado 
      FROM "Empleados" 
     WHERE "claveEmpleado" = p_claveEmpleado;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El empleado % no existe en el sistema', p_claveEmpleado;
    END IF;

    -- 2. NUEVA VALIDACIÓN: Verificar si el empleado está activo
    IF v_estadoEmpleado = FALSE THEN
        RAISE EXCEPTION 'El empleado % está DESACTIVADO y no puede realizar operaciones de compra', p_claveEmpleado;
    END IF;

    -- 3. Validar que el empleado tenga rol activo con permisos
    IF NOT EXISTS (
        SELECT 1
          FROM "EmpleadoRol" er
          JOIN "Roles" r ON r."claveRol" = er."claveRol"
         WHERE er."claveEmpleado" = p_claveEmpleado
           AND er."fecha_fin" IS NULL
           AND r."nombre" IN ('Administrador', 'Empleado-Tienda')
    ) THEN
        RAISE EXCEPTION 'El empleado % no tiene permisos para generar compras, se requiere rol Administrador o Empleado-Tienda',
            p_claveEmpleado;
    END IF;

    -- Validar tipo de compra
    IF p_tipo_compra NOT IN ('Pedido', 'Directa') THEN
        RAISE EXCEPTION 'Tipo de compra inválido: %, debe ser Pedido o Directa', p_tipo_compra;
    END IF;

    -- Validar que el total sea mayor a cero
    IF p_total <= 0 THEN
        RAISE EXCEPTION 'El total de la compra debe ser mayor a cero';
    END IF;

    -- Generar clave de compra
    v_claveCompra := generar_clave_compra();

    -- Insertar en Compras
    INSERT INTO "Compras" (
        "ClaveCompra", "tipo_compra", "total", "forma_pago", "ClaveEmpleado"
    ) VALUES (
        v_claveCompra, p_tipo_compra, p_total, p_forma_pago, p_claveEmpleado
    );

    -- ================================================================
    -- RAMA: Pedido
    -- ================================================================
    IF p_tipo_compra = 'Pedido' THEN

        -- Estados iniciales obligatorios
        IF p_estado_cumplimiento IS NULL OR p_estado_operativo IS NULL THEN
            RAISE EXCEPTION 'Debe especificar estado_cumplimiento y estado_operativo al registrar un Pedido';
        END IF;

        IF p_estado_cumplimiento <> 'Incompleto' OR p_estado_operativo <> 'Abierta' THEN
            RAISE EXCEPTION 'En compras de tipo Pedido los estados iniciales obligatorios son Incompleto y Abierta';
        END IF;

        -- Campos exclusivos de Directa deben ser NULL
        IF p_origen IS NOT NULL OR p_referencia_pago IS NOT NULL OR p_documento_referencia IS NOT NULL THEN
            RAISE EXCEPTION 'En compras de tipo Pedido, origen, referencia_pago y documento_referencia deben ser NULL';
        END IF;

        -- Entrega obligatoria
        IF p_claveEntrega IS NULL OR TRIM(p_claveEntrega) = '' THEN
            RAISE EXCEPTION 'Debe especificar una entrega válida al registrar una compra de tipo Pedido';
        END IF;

        -- Validar que la entrega exista
        SELECT EXISTS (
            SELECT 1 FROM "Entregas" WHERE "claveEntrega" = p_claveEntrega
        ) INTO v_existeEntrega;

        IF NOT v_existeEntrega THEN
            RAISE EXCEPTION 'La entrega % no existe en el sistema', p_claveEntrega;
        END IF;

        -- Obtener tipo de pedido y total desde Pedidos
        SELECT p."tipo_pedido", p."total"
          INTO v_tipoPedido, v_totalPedido
          FROM "Pedidos" p
          JOIN "Entregas" e ON e."clavePedido" = p."clavePedido"
         WHERE e."claveEntrega" = p_claveEntrega;

        -- Validar que el total coincida con el del pedido
        IF p_total <> v_totalPedido THEN
            RAISE EXCEPTION 'El total de la compra (%) no coincide con el total del pedido (%)',
                p_total, v_totalPedido;
        END IF;

        -- Validaciones según tipo de pedido
        IF v_tipoPedido = 'Empresa' THEN
            IF p_folio IS NULL OR TRIM(p_folio) = '' OR 
               p_factura_proveedor IS NULL OR TRIM(p_factura_proveedor) = '' THEN
                RAISE EXCEPTION 'Error: El Folio y la Factura son obligatorios. No se permiten campos vacíos para empresas.';
            END IF;
        ELSIF v_tipoPedido = 'Independiente' THEN
            IF p_folio IS NULL OR TRIM(p_folio) = '' THEN
                p_folio := 'No tiene';
            END IF;
            IF p_factura_proveedor IS NULL OR TRIM(p_factura_proveedor) = '' THEN
                p_factura_proveedor := 'No tiene';
            END IF;
        ELSE
            RAISE EXCEPTION 'Tipo de pedido inválido en la entidad Pedidos: %', v_tipoPedido;
        END IF;

        -- Insertar en CompraPedido
        INSERT INTO "CompraPedido" (
            "claveCompra", "folio", "factura_proveedor", "claveEntrega",
            "estado_cumplimiento", "estado_operativo"
        ) VALUES (
            v_claveCompra, p_folio, p_factura_proveedor, p_claveEntrega,
            p_estado_cumplimiento, p_estado_operativo
        );

    -- ================================================================
    -- RAMA: Directa
    -- ================================================================
    ELSIF p_tipo_compra = 'Directa' THEN

        -- Campos exclusivos de Pedido deben ser NULL
        IF p_claveEntrega IS NOT NULL THEN
            RAISE EXCEPTION 'Las compras directas no pueden tener entrega asociada';
        END IF;

        IF p_folio IS NOT NULL OR p_factura_proveedor IS NOT NULL THEN
            RAISE EXCEPTION 'Folio y factura proveedor deben ser NULL en compras directas';
        END IF;

        IF p_estado_cumplimiento IS NOT NULL OR p_estado_operativo IS NOT NULL THEN
            RAISE EXCEPTION 'En compras directas no se usan estado_cumplimiento ni estado_operativo';
        END IF;

        -- Origen obligatorio
        IF p_origen IS NULL THEN
            RAISE EXCEPTION 'El campo origen es obligatorio en compras directas';
        END IF;

        -- Validaciones según origen
        IF p_origen = 'Centro Comercial' THEN
            IF p_referencia_pago IS NULL OR TRIM(p_referencia_pago) = '' OR 
               p_documento_referencia IS NULL OR TRIM(p_documento_referencia) = '' THEN
                RAISE EXCEPTION 'Error: Referencia de pago y documento de referencia son obligatorios para Centro Comercial.';
            END IF;
        ELSIF p_origen = 'Mercado' THEN
            NULL;
        ELSE
            RAISE EXCEPTION 'Origen inválido: %, debe ser Mercado o Centro Comercial', p_origen;
        END IF;

        -- Insertar en compradirecta
        INSERT INTO "compradirecta" (
            "claveCompra", "referencia_pago", "documento_referencia", "origen", "estado"
        ) VALUES (
            v_claveCompra, p_referencia_pago, p_documento_referencia, p_origen, 'Abierta'
        );

    END IF;

END;
$$;


/* Procedure detalle entregas */
CREATE OR REPLACE PROCEDURE insertar_detalle_entrega(
    p_claveentrega      VARCHAR(18),
    p_claveproveedor    VARCHAR(18),
    p_claveproducto     VARCHAR(18),
    p_cantidad          NUMERIC,
    p_preciounitario    DOUBLE PRECISION,
    p_observaciones     VARCHAR(100),
    p_clavecompra       VARCHAR(18),
    p_claveunidadcompra VARCHAR(18),
    p_tipo_detalle      VARCHAR(20)
)
LANGUAGE plpgsql
AS $proc$
DECLARE
    v_tipoProducto          VARCHAR(20);
    v_cantidadPedida        NUMERIC;
    v_claveEntregaCompra    VARCHAR(18);
    v_proveedorPedido       VARCHAR(18);
    v_factor                NUMERIC;
    v_cantidad_equivalente  NUMERIC;
    v_precio_normalizado    DOUBLE PRECISION;
    v_totalCompra           NUMERIC(10,2);
    v_totalEntregaSinExtras NUMERIC(10,2);
    extra_flag              BOOLEAN; 
BEGIN
    -- 1. VALIDACIÓN DE NULOS (CAMPOS OBLIGATORIOS)
    IF p_claveentrega IS NULL OR p_claveproveedor IS NULL OR p_claveproducto IS NULL
       OR p_cantidad IS NULL OR p_preciounitario IS NULL OR p_clavecompra IS NULL 
       OR p_claveunidadcompra IS NULL OR p_tipo_detalle IS NULL THEN
        RAISE EXCEPTION 'Error: Ningún parámetro esencial puede ser NULL';
    END IF;

    -- 2. VALIDACIÓN DE EXISTENCIA FÍSICA (TABLAS MAESTRAS)
    -- ¿Existe la Entrega?
    IF NOT EXISTS (SELECT 1 FROM "Entregas" WHERE "claveEntrega" = p_claveentrega) THEN
        RAISE EXCEPTION 'Error: La entrega % no existe.', p_claveentrega;
    END IF;

    -- ¿Existe el Proveedor?
    IF NOT EXISTS (SELECT 1 FROM "Proveedores" WHERE "claveProveedor" = p_claveproveedor) THEN
        RAISE EXCEPTION 'Error: El proveedor % no existe.', p_claveproveedor;
    END IF;

    -- ¿Existe el Producto?
    SELECT "tipo_producto" INTO v_tipoProducto FROM "Productos" WHERE "claveProducto" = p_claveproducto;
    IF v_tipoProducto IS NULL THEN 
        RAISE EXCEPTION 'Error: El producto % no existe.', p_claveproducto; 
    END IF;

    -- ¿Existe la Compra?
    IF NOT EXISTS (SELECT 1 FROM "Compras" WHERE "claveCompra" = p_clavecompra) THEN
        RAISE EXCEPTION 'Error: La compra % no existe.', p_clavecompra;
    END IF;

    -- 3. VALIDACIÓN DE PROVEEDOR TITULAR DEL PEDIDO
    SELECT p."claveProveedor" INTO v_proveedorPedido
      FROM "Pedidos" p
      JOIN "Entregas" e ON e."clavePedido" = p."clavePedido"
     WHERE e."claveEntrega" = p_claveentrega;

    IF v_proveedorPedido IS NULL THEN
        RAISE EXCEPTION 'Error: No se encontró un pedido asociado a la entrega %', p_claveentrega;
    END IF;

    IF p_claveproveedor <> v_proveedorPedido THEN
        RAISE EXCEPTION 'Error de Seguridad: El proveedor % no es el titular del pedido original.', p_claveproveedor;
    END IF;

    -- 4. VALIDAR RELACIÓN PRODUCTO-PROVEEDOR (CATÁLOGO)
    IF NOT EXISTS (
        SELECT 1 FROM "ProductoProveedor" 
        WHERE TRIM("claveProveedor") = TRIM(p_claveproveedor) 
          AND TRIM("claveProducto") = TRIM(p_claveproducto)
    ) THEN
        RAISE EXCEPTION 'Error: El proveedor % no está autorizado para surtir el producto %', p_claveproveedor, p_claveproducto;
    END IF;

    -- 5. VALIDAR REGLAS DE PRECIO SEGÚN TIPO
    IF p_tipo_detalle = 'PromocionRegalada' AND p_preciounitario <> 0 THEN
        RAISE EXCEPTION 'Error: Las promociones de regalo deben tener precio unitario 0';
    END IF;

    IF p_tipo_detalle IN ('Pedido','PromocionPagada') AND p_preciounitario <= 0 THEN
        RAISE EXCEPTION 'Error: El precio unitario debe ser mayor a 0';
    END IF;

    -- 6. VALIDAR VÍNCULO COMPRA-ENTREGA (Bloqueo si no es CompraPedido)
    IF NOT EXISTS (SELECT 1 FROM "CompraPedido" WHERE "claveCompra" = p_clavecompra) THEN
        RAISE EXCEPTION 'Error: La compra % es de tipo DIRECTA. Esta función solo permite Compras de tipo PEDIDO.', p_clavecompra;
    END IF;

    SELECT cp."claveEntrega" INTO v_claveEntregaCompra
      FROM "CompraPedido" cp WHERE cp."claveCompra" = p_clavecompra;

    IF v_claveEntregaCompra IS NULL OR v_claveEntregaCompra <> p_claveentrega THEN
        RAISE EXCEPTION 'Error: La compra % no pertenece a la entrega %', p_clavecompra, p_claveentrega;
    END IF;

    -- 7. OBTENER FACTOR Y NORMALIZAR
    SELECT eu."factor_conversion" INTO v_factor 
      FROM "EquivalenciasUnidad" eu
     WHERE TRIM(eu."claveProducto") = TRIM(p_claveproducto) 
       AND TRIM(eu."claveUnidadCompra") = TRIM(p_claveunidadcompra);

    IF v_factor IS NULL THEN
        RAISE EXCEPTION 'Error: No existe factor de conversión para producto % y unidad %', p_claveproducto, p_claveunidadcompra;
    END IF;

    v_cantidad_equivalente := p_cantidad * v_factor;
    v_precio_normalizado   := p_preciounitario / v_factor;

    -- Bloqueo de productos individuales
    IF v_tipoProducto = 'Individual' THEN 
        RAISE EXCEPTION 'Error: No se pueden agregar productos individuales directamente.'; 
    END IF;

    -- 8. LÓGICA DE CONTROL DE ASIENTOS (ESPEJO -> EXTRA)
    SELECT dp."cantidad" INTO v_cantidadPedida
      FROM "DetallePedido" dp
      JOIN "Entregas" e ON e."clavePedido" = dp."clavePedido"
     WHERE e."claveEntrega" = p_claveentrega
       AND dp."claveProducto" = p_claveproducto
       AND dp."tipo_detalle" = p_tipo_detalle;

    -- CARRIL A: PROMOCIONES
    IF p_tipo_detalle IN ('PromocionPagada', 'PromocionRegalada') THEN
        IF v_cantidadPedida IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM "DetalleEntrega" 
            WHERE "claveEntrega" = p_claveentrega AND "claveProducto" = p_claveproducto 
              AND "tipo_detalle" = p_tipo_detalle AND "extra" = FALSE
        ) THEN
            extra_flag := FALSE;
            IF ABS(v_cantidad_equivalente - v_cantidadPedida) > 0.0001 THEN
                RAISE EXCEPTION 'Error de Espejo: La cantidad de promo no coincide con el pedido.';
            END IF;
        ELSE
            IF EXISTS (
                SELECT 1 FROM "DetalleEntrega" 
                WHERE "claveEntrega" = p_claveentrega AND "claveProducto" = p_claveproducto 
                  AND "tipo_detalle" = p_tipo_detalle AND "extra" = TRUE
            ) THEN
                RAISE EXCEPTION 'Error: Ya existe un registro extra de esta promoción.';
            END IF;
            extra_flag := TRUE;
        END IF;

    -- CARRIL B: TIPO PEDIDO
    ELSIF p_tipo_detalle = 'Pedido' THEN
        IF v_cantidadPedida IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM "DetalleEntrega" 
            WHERE "claveEntrega" = p_claveentrega AND "claveProducto" = p_claveproducto 
              AND "tipo_detalle" = 'Pedido' AND "extra" = FALSE
        ) THEN
            extra_flag := FALSE;
            IF ABS(v_cantidad_equivalente - v_cantidadPedida) > 0.0001 THEN
                RAISE EXCEPTION 'Error: Cantidad de pedido no coincide con la original.';
            END IF;
        ELSE
            RAISE EXCEPTION 'Error: El Pedido ya existe o no está en la orden original.';
        END IF;
    ELSE
        RAISE EXCEPTION 'Error: Tipo de detalle % no reconocido.', p_tipo_detalle;
    END IF;

    -- 9. VALIDAR LÍMITE DE TOTAL DE COMPRA
    SELECT c."total" INTO v_totalCompra FROM "Compras" c
      JOIN "CompraPedido" cp ON cp."claveCompra" = c."claveCompra"
     WHERE cp."claveEntrega" = p_claveentrega;

    SELECT COALESCE(SUM("subtotal"), 0) INTO v_totalEntregaSinExtras
      FROM "DetalleEntrega" WHERE "claveEntrega" = p_claveentrega AND "extra" = FALSE;

    IF (v_totalEntregaSinExtras + (v_cantidad_equivalente * v_precio_normalizado)) > v_totalCompra THEN
        RAISE EXCEPTION 'Error: El subtotal acumulado superaría el total autorizado en la compra.';
    END IF;

    -- 10. INSERCIÓN FINAL
    INSERT INTO "DetalleEntrega" (
        "claveEntrega", "claveProveedor", "claveProducto", "claveCompra",
        "claveUnidadCompra", "cantidad", "precioUnitario", "subtotal",
        "observaciones", "tipo_detalle", "extra"
    )
    VALUES (
        p_claveentrega, p_claveproveedor, p_claveproducto, p_clavecompra,
        p_claveunidadcompra, v_cantidad_equivalente, v_precio_normalizado,   
        (v_cantidad_equivalente * v_precio_normalizado),
        TRIM(COALESCE(p_observaciones, '')), p_tipo_detalle, extra_flag
    );

END;
$proc$;

/* EJECUTAMOS EL TIPO DE ENUM PARA VER NOMENCLATURA PEDIDOS */
SELECT enumlabel 
FROM pg_enum 
JOIN pg_type ON pg_enum.enumtypid = pg_type.oid 
WHERE pg_type.typname = 'tipo_pedido_enum';


CREATE OR REPLACE FUNCTION generar_clave_usuario()
RETURNS TEXT AS $$
DECLARE
    nueva_clave TEXT;
BEGIN
    LOOP
        -- Genera una clave aleatoria tipo EMPLE-123456
        nueva_clave := 'USER-' || lpad((trunc(random() * 1000000))::text, 6, '0');

        -- Verifica que no exista ya en la tabla
        EXIT WHEN NOT EXISTS (
            SELECT 1 FROM "Usuarios" WHERE "UsuarioId" = nueva_clave
        );
    END LOOP;

    RETURN nueva_clave;
END;
$$ LANGUAGE plpgsql;



INSERT INTO "Usuarios" (
    "NombreUsuario",
    "ApellidoPaterno",
    "ApellidoMaterno",
    "Telefono",
    "CorreoElectronico",
    "Contrasena",
    "Rol"
)
VALUES (
    'Admin',
    'Reyes',
    'Sistema',
    '2711234567',
    'admin@abarrotes.com',
    'Admin1234!',   -- ⚠️ Cámbiala por un hash bcrypt en producción
    'Administrador'
);

SELECT * FROM "Usuarios";




