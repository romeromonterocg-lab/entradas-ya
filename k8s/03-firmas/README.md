# Parte 3 · Imágenes y firmas

Commit de las imágenes: `39e88051627e8e3d046b4ac3c642097fb36fcb0b`.
Cada YAML usa la imagen por digest (`@sha256:...`).

Regla de verificación (la misma del pipeline):

    cosign verify <imagen@sha256:...> \
      --certificate-identity-regexp '^https://github\.com/romeromonterocg-lab/entradas-ya/\.github/workflows/firmar-imagenes\.yml@.+$' \
      --certificate-oidc-issuer https://token.actions.githubusercontent.com

Para cambiar de commit: `./verificar-firmas.sh <commit>` (en la raíz) y copiar los
digests de `.env.firmado` a los 8 YAML.
