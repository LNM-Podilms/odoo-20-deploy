# Imagen de Odoo 20 Community con las dependencias Python del módulo mcp_server
# (much. Consulting, https://apps.odoo.com/apps/modules/20.0/mcp_server).
# La usa compose.yaml (servicios init y web); el código del módulo NO va en la
# imagen: se monta desde addons/mcp_server como cualquier addon extra.
ARG ODOO_TAG=20.0
FROM odoo:${ODOO_TAG}

USER root

# - authlib < 1.7: el módulo exige authlib>=1.6.12,<1.7.0 (su requirements.txt fija 1.6.12).
# - --no-deps: authlib depende de cryptography; si pip la actualiza, deja de coincidir
#   con el pyOpenSSL de la imagen y Odoo falla con "module 'lib' has no attribute 'GEN_EMAIL'".
# - --break-system-packages: la imagen es Ubuntu 24.04 (PEP 668) y Odoo usa el Python del sistema.
# defusedxml ya viene en la imagen.
RUN pip3 install --no-cache-dir --break-system-packages --no-deps \
        "authlib==1.6.12" \
        "packaging" \
    && python3 -c "import authlib, packaging, defusedxml, cryptography, OpenSSL; print('authlib', authlib.__version__, '| cryptography', cryptography.__version__)"

USER odoo
