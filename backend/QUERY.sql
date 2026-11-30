-----------------------------------------------------------------------------------------------------------------

CREATE OR REPLACE PROCEDURE public.sp_cancelar_reservas_vencidas_asignadas(
    IN _actualizadopor integer,
    INOUT _exitoso integer DEFAULT 0,
    INOUT _mensaje text DEFAULT '',
    INOUT _cantidad integer DEFAULT 0
)
LANGUAGE plpgsql
AS $procedure$
BEGIN
    UPDATE "Reserva"
    SET "EstadoOperacion"    = 'CANCELADO',
        "MotivoCancelacion"  = 'Vencimiento de plazo de servicio',
        "FechaActualizacion" = NOW(),
        "ActualizadoPor"     = _actualizadopor,
        "IdGrua"             = NULL,
        "IdOperador"         = NULL
    WHERE "Estado" = 'ACTIVO'
      AND "EstadoOperacion" = 'ASIGNADO'
      AND "FechaServicio"::date < CURRENT_DATE;

    GET DIAGNOSTICS _cantidad = ROW_COUNT;

    _exitoso := 1;
    _mensaje := 'Reservas vencidas canceladas correctamente.';

EXCEPTION WHEN OTHERS THEN
    _exitoso := 0;
    _mensaje := SQLERRM;
    _cantidad := 0;
END;
$procedure$;

CALL public.sp_cancelar_reservas_vencidas_asignadas(
    1,
    0,
    '',
    0
);

-----------------------------------------------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.fn_listreservas(
    _estadooperacion character varying,
    _id integer,
    _fechainicio date,
    _fechafin date,
    _idoperador integer,
    _idgrua integer,
    _estadoadministrativo character varying,
    _idcliente integer,
    _pagina integer DEFAULT NULL::integer,
    _tamano integer DEFAULT NULL::integer,
    _direccion character varying DEFAULT NULL::character varying,
    _nombreoperador character varying DEFAULT NULL::character varying,
    _placagrua character varying DEFAULT NULL::character varying,
    _nombrecliente character varying DEFAULT NULL::character varying
)
RETURNS TABLE(
    "Id" integer,
    "DireccionOrigen" text,
    "CoordLatOrigen" character varying,
    "CoordLonOrigen" character varying,
    "DireccionDestino" text,
    "CoordLatDestino" character varying,
    "CoordLonDestino" character varying,
    "CantidadCarga" smallint,
    "FechaServicio" character varying,
    "HoraInicio" character varying,
    "HoraFin" character varying,
    "NroBloques" integer,
    "DistanciaKm" numeric,
    "TiempoEstimado" integer,
    "TiempoManiobra" integer,
    "TiempoRetorno" integer,
    "Estado" character varying,
    "EstadoOperacion" character varying,
    "NombreCliente" text,
	"Empresa" text,
    "GruaAsignada" text,
    "OperadorAsignado" text,
    "Vehiculos" json,
    "FechaHoraFormateada" text,
    "CantidadVehiculos" integer,
    "EstadoAdministrativo" character varying,
    "Costo" numeric,
    "NombreCompletoOperador" text,
    "PlacaGrua" character varying,
    "CostoKm" numeric,
    "CostoBase" numeric, 
	"MotivoCancelacion" character varying
)
LANGUAGE plpgsql
AS $function$
BEGIN
    RETURN QUERY
    SELECT
        r."Id",
        r."DireccionOrigen",
        r."CoordLatOrigen",
        r."CoordLonOrigen",
        r."DireccionDestino",
        r."CoordLatDestino",
        r."CoordLonDestino",
        r."CantidadCarga",
        TO_CHAR(r."FechaServicio", 'YYYY-MM-DD')::VARCHAR(10),
        TO_CHAR(r."HoraInicio", 'HH24:MI')::VARCHAR(5),
        TO_CHAR(r."HoraFin", 'HH24:MI')::VARCHAR(5),
        r."NroBloques",
        r."DistanciaKm",
        r."TiempoEstimado",
        r."TiempoManiobra",
        r."TiempoRetorno",
        r."Estado",
        r."EstadoOperacion",
        (u_c."Nombres" || ' ' || u_c."Apellidos")::TEXT,
		c."Empresa"::TEXT,

        CASE
            WHEN g."Id" IS NOT NULL THEN
                g."Placa" || ' - ' || g."Marca" || ' ' || g."Modelo"
            ELSE NULL
        END::TEXT,

        CASE
            WHEN o."Id" IS NOT NULL THEN
                u."Nombres" || ' ' || u."Apellidos"
            ELSE NULL
        END::TEXT,

        COALESCE(
            (
                SELECT json_agg(
                    json_build_object(
                        'Placa', v."Placa",
                        'Modelo', v."Modelo",
                        'Tipo', v."Tipo",
                        'Observacion', v."Observacion"
                    )
                    ORDER BY v."Id"
                )
                FROM "Vehiculo" v
                WHERE v."IdReserva" = r."Id"
                  AND v."Estado" = 'ACTIVO'
            ),
            '[]'::json
        ),

        TO_CHAR(r."FechaServicio", 'DD/MM/YYYY')
            || ' · '
            || TO_CHAR(r."HoraInicio", 'HH24:MI'),

        (
            SELECT COUNT(*)::INT
            FROM "Vehiculo" v2
            WHERE v2."IdReserva" = r."Id"
              AND v2."Estado" = 'ACTIVO'
        ),

        r."EstadoAdministrativo",

        (
            (r."CostoKm" * r."DistanciaKm" + r."CostoBase")
            * r."CantidadCarga"
        )::DECIMAL(10, 2),

        CASE
            WHEN o."Id" IS NOT NULL THEN
                (u."Nombres" || ' ' || u."Apellidos")::TEXT
            ELSE NULL
        END,

        g."Placa"::VARCHAR(20),
        r."CostoKm"::DECIMAL(10, 2),
        r."CostoBase"::DECIMAL(10, 2),
		r."MotivoCancelacion"

    FROM "Reserva" r

    LEFT JOIN "Grua" g
        ON g."Id" = r."IdGrua"

    LEFT JOIN "Operador" o
        ON o."Id" = r."IdOperador"

    LEFT JOIN "Usuario" u
        ON o."IdUsuario" = u."Id"

    LEFT JOIN "Cliente" c
        ON c."Id" = r."IdCliente"

    LEFT JOIN "Usuario" u_c
        ON u_c."Id" = c."IdUsuario"

    WHERE
        (_EstadoOperacion IS NULL OR r."EstadoOperacion" = _EstadoOperacion)
        AND (_Id IS NULL OR r."Id" = _Id)
        AND (_FechaInicio IS NULL OR r."FechaServicio" >= _FechaInicio)
        AND (_FechaFin IS NULL OR r."FechaServicio" <= _FechaFin)
        AND (_IdOperador IS NULL OR r."IdOperador" = _IdOperador)
        AND (_IdGrua IS NULL OR r."IdGrua" = _IdGrua)
        AND (_EstadoAdministrativo IS NULL OR r."EstadoAdministrativo" = _EstadoAdministrativo)
        AND (_IdCliente IS NULL OR r."IdCliente" = _IdCliente)

        AND (
            _Direccion IS NULL
            OR _Direccion = ''
            OR r."DireccionOrigen" ILIKE '%' || _Direccion || '%'
            OR r."DireccionDestino" ILIKE '%' || _Direccion || '%'
        )

        AND (
            _NombreOperador IS NULL
            OR _NombreOperador = ''
            OR (u."Nombres" || ' ' || u."Apellidos") ILIKE '%' || _NombreOperador || '%'
        )

        AND (
            _PlacaGrua IS NULL
            OR _PlacaGrua = ''
            OR g."Placa" ILIKE '%' || _PlacaGrua || '%'
        )

        AND (
            _NombreCliente IS NULL
            OR _NombreCliente = ''
            OR (u_c."Nombres" || ' ' || u_c."Apellidos") ILIKE '%' || _NombreCliente || '%'
        )

        AND r."Estado" = 'ACTIVO'

    ORDER BY
        CASE
            WHEN _EstadoOperacion = 'RESERVADO'
                 AND r."FechaServicio" >= CURRENT_DATE THEN 0
            WHEN _EstadoOperacion = 'RESERVADO' THEN 1
            ELSE 0
        END,

        CASE
            WHEN _EstadoOperacion = 'RESERVADO' THEN r."FechaServicio"
        END ASC,

        CASE
            WHEN _EstadoOperacion = 'RESERVADO' THEN r."HoraInicio"
        END ASC,

        CASE
            WHEN _EstadoOperacion = 'RESERVADO' THEN r."HoraFin"
        END ASC,

        CASE
            WHEN _EstadoOperacion = 'RESERVADO' THEN r."Id"
        END DESC,
		
		CASE 
			WHEN _EstadoOperacion = 'CANCELADO' 
			THEN r."Id" 
		END DESC,

        CASE
            WHEN _EstadoOperacion <> 'RESERVADO'
                 OR _EstadoOperacion IS NULL THEN r."FechaServicio"
        END DESC,

        CASE
            WHEN _EstadoOperacion <> 'RESERVADO'
                 OR _EstadoOperacion IS NULL THEN r."HoraInicio"
        END DESC,

        CASE
            WHEN _EstadoOperacion <> 'RESERVADO'
                 OR _EstadoOperacion IS NULL THEN r."HoraFin"
        END DESC,

        r."Id" DESC

    LIMIT _Tamano
    OFFSET (COALESCE(_Pagina, 1) - 1) * COALESCE(_Tamano, 0);

END;
$function$;