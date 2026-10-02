import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";

const ALLOWED_ROLES = [
  "jefe_planta",
  "mercaderista",
  "almacenero",
];

export default {
  fetch: withSupabase({ auth: "user" }, async (req, ctx) => {
    try {
      const userId = ctx.userClaims?.sub ?? ctx.jwtClaims?.sub;

      if (!userId) {
        return Response.json(
          { error: "Usuario no autenticado." },
          { status: 401 },
        );
      }

      const body = await req.json();

      const email = String(body.email ?? "").trim().toLowerCase();
      const password = String(body.password ?? "");
      const fullName = String(body.full_name ?? "").trim();
      const organizationName = String(
        body.organization_name ?? "",
      ).trim();
      const role = String(body.role ?? "").trim();

      // Validaciones
      if (
        !email ||
        !password ||
        !fullName ||
        !organizationName ||
        !role
      ) {
        return Response.json(
          {
            error:
              "Todos los campos son obligatorios.",
          },
          { status: 400 },
        );
      }

      if (password.length < 6) {
        return Response.json(
          {
            error:
              "La contraseña debe tener al menos 6 caracteres.",
          },
          { status: 400 },
        );
      }

      if (!ALLOWED_ROLES.includes(role)) {
        return Response.json(
          {
            error: "El rol seleccionado no es válido.",
          },
          { status: 400 },
        );
      }

      // ---------------------------------------------------------
      // 1. Verificar que quien ejecuta la función sea SYSADMIN
      // ---------------------------------------------------------

      const { data: callerProfile, error: callerError } =
        await ctx.supabaseAdmin
          .from("profiles")
          .select("id, role, status")
          .eq("id", userId)
          .maybeSingle();

      if (callerError) {
        console.error("Error obteniendo perfil:", callerError);

        return Response.json(
          {
            error: "No se pudo verificar el perfil del administrador.",
            details: callerError.message,
            code: callerError.code,
            hint: callerError.hint,
          },
          { status: 500 },
        );
      }

      if (!callerProfile) {
        return Response.json(
          {
            error: "El perfil del usuario no existe.",
          },
          { status: 403 },
        );
      }

      if (callerProfile.role !== "sysadmin") {
        return Response.json(
          {
            error:
              "No tienes permisos para crear usuarios corporativos.",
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
      // 2. Crear la organización
      // ---------------------------------------------------------

      const { data: organization, error: organizationError } =
        await ctx.supabaseAdmin
          .from("organizations")
          .insert({
            name: organizationName,
            status: "active",
          })
          .select("id, name, status")
          .single();

      if (organizationError) {
        console.error(
          "Error creando organización:",
          organizationError,
        );

        return Response.json(
          {
            error:
              "No se pudo crear la organización. Es posible que ya exista.",
            details: organizationError.message,
          },
          { status: 400 },
        );
      }

      // ---------------------------------------------------------
      // 3. Crear usuario en Supabase Auth
      // ---------------------------------------------------------

      const { data: authData, error: authError } =
        await ctx.supabaseAdmin.auth.admin.createUser({
          email,
          password,
          email_confirm: true,
          user_metadata: {
            full_name: fullName,
            organization_id: organization.id,
            role,
          },
        });

      if (authError || !authData.user) {
        console.error(
          "Error creando usuario Auth:",
          authError,
        );

        // Rollback de organización
        await ctx.supabaseAdmin
          .from("organizations")
          .delete()
          .eq("id", organization.id);

        return Response.json(
          {
            error:
              authError?.message ??
              "No se pudo crear el usuario.",
          },
          { status: 400 },
        );
      }

      const newUserId = authData.user.id;

      // ---------------------------------------------------------
      // 4. Actualizar el perfil creado automáticamente
      // ---------------------------------------------------------

      const { error: profileError } =
        await ctx.supabaseAdmin
          .from("profiles")
          .update({
            organization_id: organization.id,
            full_name: fullName,
            role,
            status: "active",
          })
          .eq("id", newUserId);

      if (profileError) {
        console.error(
          "Error actualizando perfil:",
          profileError,
        );

        // Rollback del usuario Auth
        await ctx.supabaseAdmin.auth.admin.deleteUser(
          newUserId,
        );

        // Rollback de organización
        await ctx.supabaseAdmin
          .from("organizations")
          .delete()
          .eq("id", organization.id);

        return Response.json(
          {
            error:
              "El usuario fue creado pero no se pudo completar su perfil.",
            details: profileError.message,
          },
          { status: 500 },
        );
      }

      // ---------------------------------------------------------
      // 5. Respuesta exitosa
      // ---------------------------------------------------------

      return Response.json(
        {
          success: true,
          message: "Usuario corporativo creado correctamente.",
          user: {
            id: newUserId,
            email,
            full_name: fullName,
            role,
            status: "active",
          },
          organization: {
            id: organization.id,
            name: organization.name,
            status: organization.status,
          },
        },
        { status: 201 },
      );
    } catch (error) {
      console.error("Error inesperado:", error);

      return Response.json(
        {
          error: "Error interno del servidor.",
        },
        { status: 500 },
      );
    }
  }),
};