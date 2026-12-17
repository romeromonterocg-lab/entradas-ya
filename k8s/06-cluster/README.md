# Parte 6: clúster EKS y accesos

- Clúster: `entradasya` · Región: `us-east-1` · Namespace: `entradasya`
- Nodos: 2 x `m7i-flex.large` (la cuenta solo admite tipos del plan gratuito), Kubernetes 1.37
- Almacenamiento: StorageClass `gp3` (predeterminada, `ebs.csi.aws.com`)

## Conectarse

    aws configure --profile entradasya
    aws eks update-kubeconfig --name entradasya --region us-east-1 --profile entradasya
    kubectl get nodes
    kubectl auth can-i create deployments -n entradasya

## Accesos

- Usuarios IAM en el grupo `entradasya-equipo`, cada uno con su propia clave. En el clúster: edición en el namespace `entradasya` y lectura en todo el clúster.
- Rol `entradasya-github-deploy` para el pipeline (OIDC, sin llaves guardadas): acepta las ramas `main` y `cinco`, y edita solo en `entradasya`.
- Variables del repositorio que usa el pipeline: `AWS_ROLE_ARN`, `EKS_CLUSTER_NAME`, `AWS_REGION`.

## Archivos

- `cluster.yaml`, `namespace.yaml`, `storageclass.yaml`, `prueba-disco.yaml`
- `iam/`: plantillas de las políticas (con `<CUENTA>`)

## Crear y borrar

    eksctl create cluster -f k8s/06-cluster/cluster.yaml
    kubectl apply -f k8s/06-cluster/namespace.yaml
    kubectl apply -f k8s/06-cluster/storageclass.yaml
    eksctl delete cluster -f k8s/06-cluster/cluster.yaml

Mientras el clúster exista se cobra por hora. Si una pila de CloudFormation tiene protección contra eliminación, hay que desactivarla antes de borrar.
