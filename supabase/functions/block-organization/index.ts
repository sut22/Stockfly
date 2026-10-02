import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";

const ALLOWED_STATUSES = [
  "active",
  "inactive",
  "blocked",
];

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    try {
      // ---------------------------------------------------------
      // 1. Obtener usuario autenticado
      // ---------------------------------------------------------

      const userId = ctx.userClaims?.sub ?? ctx.jwtClaims?.sub;

      if (!userId) {
        return Response.json(
          {
            error: "Usuario no autenticado.",
          },
          { status: 401 },
        );
      }

      // ---------------------------------------------------------
      // 2. Leer información enviada desde Flutter
      // ---------------------------------------------------------

      const body = await req.json();

      const organizationId = String(
        body.organization_id ?? "",
      ).trim();

      const status = String(
        body.status ?? "",
      ).trim();

      if (!organizationId || !status) {
        return Response.json(
          {
            error:
              "organization_id y status son obligatorios.",
          },
          { status: 400 },
        );
      }

      if (!ALLOWED_STATUSES.includes(status)) {
        return Response.json(
          {
            error: "El estado de organización no es válido.",
          },
          { status: 400 },
        );
      }

      // ---------------------------------------------------------
      // 3. Verificar que el usuario sea SYSADMIN
      // ---------------------------------------------------------

      const { data: callerProfile, error: callerError } =
        await ctx.supabaseAdmin
          .from("profiles")
          .select("id, role, status")
          .eq("id", userId)
          .maybeSingle();

      if (callerError) {
        console.error(
          "Error obteniendo perfil del administrador:",
          callerError,
        );

        return Response.json(
          {
            error:
              "No se pudo verificar el perfil del administrador.",
            details: callerError.message,
            code: callerError.code,
          },
          { status: 500 },
        );
      }

      if (!callerProfile) {
        return Response.json(
          {
            error:
              "El perfil del administrador no existe.",
          },
          { status: 403 },
        );
      }

      if (callerProfile.role !== "sysadmin") {
        return Response.json(
          {
            error:
              "No tienes permisos para administrar organizaciones.",
          },
          { status: 403 },
        );
      }

      if (callerProfile.status !== "active") {
        return Response.json(
          {
            error:
              "La cuenta del administrador no está activa.",
          },
          { status: 403 },
        );
      }

      // ---------------------------------------------------------
      // 4. Verificar que la organización exista
      // ---------------------------------------------------------

      const { data: organization, error: organizationError } =
        await ctx.supabaseAdmin
          .from("organizations")
          .select("id, name, status")
          .eq("id", organizationId)
          .maybeSingle();

      if (organizationError) {
        console.error(
          "Error obteniendo organización:",
          organizationError,
        );

        return Response.json(
          {
            error:
              "No se pudo consultar la organización.",
            details: organizationError.message,
          },
          { status: 500 },
        );
      }

      if (!organization) {
        return Response.json(
          {
            error: "La organización no existe.",
          },
          { status: 404 },
        );
      }

      // ---------------------------------------------------------
      // 5. Actualizar estado de la organización
      // ---------------------------------------------------------

      const { error: updateOrganizationError } =
        await ctx.supabaseAdmin
          .from("organizations")
          .update({
            status,
          })
          .eq("id", organizationId);

      if (updateOrganizationError) {
        console.error(
          "Error actualizando organización:",
          updateOrganizationError,
        );

        return Response.json(
          {
            error:
              "No se pudo actualizar el estado de la organización.",
            details: updateOrganizationError.message,
          },
          { status: 500 },
        );
      }

      // ---------------------------------------------------------
      // 6. Obtener usuarios de la organización
      // ---------------------------------------------------------

      const { data: members, error: membersError } =
        await ctx.supabaseAdmin
          .from("profiles")
          .select("id, status")
          .eq("organization_id", organizationId);

      if (membersError) {
        console.error(
          "Error obteniendo usuarios:",
          membersError,
        );

        return Response.json(
          {
            error:
              "La organización cambió de estado, pero no se pudieron consultar sus usuarios.",
            details: membersError.message,
          },
          { status: 500 },
        );
      }

      const memberIds = (members ?? [])
        .map((member) => member.id as string)
        .filter((id) => id !== userId);

      // ---------------------------------------------------------
      // 7. Sincronizar estado de los usuarios
      // ---------------------------------------------------------

      if (status === "active") {
        await ctx.supabaseAdmin
          .from("profiles")
          .update({
            status: "active",
          })
          .eq("organization_id", organizationId);
      } else {
        await ctx.supabaseAdmin
          .from("profiles")
          .update({
            status,
          })
          .eq("organization_id", organizationId);
      }

      // ---------------------------------------------------------
      // 8. Cerrar sesiones cuando la organización
      //    queda inactiva o bloqueada
      // ---------------------------------------------------------

      if (
        (status === "inactive" || status === "blocked") &&
        memberIds.length > 0
      ) {
        for (const memberId of memberIds) {
          try {
            await ctx.supabaseAdmin.auth.admin.signOut(
              memberId,
              "global",
            );
          } catch (error) {
            console.error(
              `No se pudo cerrar la sesión del usuario ${memberId}:`,
              error,
            );
          }
        }
      }

      // ---------------------------------------------------------
      // 9. Respuesta
      // ---------------------------------------------------------

      return Response.json(
        {
          success: true,
          message:
            "Estado de la organización actualizado correctamente.",
          organization: {
            id: organization.id,
            name: organization.name,
            previous_status: organization.status,
            status,
          },
          affected_users: memberIds.length,
          sessions_closed:
            status === "inactive" || status === "blocked",
        },
        { status: 200 },
      );
    } catch (error) {
      console.error(
        "Error inesperado en block-organization:",
        error,
      );

      return Response.json(
        {
          error: "Error interno del servidor.",
        },
        { status: 500 },
      );
    }
  }),
};