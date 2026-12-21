# Parte 1 · Servicios A (`auth`, `events`, `payments`, `checkin`)

**Responsable:** Daza Juan  
**Namespace:** `entradasya`  

Este módulo implementa los manifiestos de Kubernetes (`Deployment` y `Service`) para los 4 microservicios principales de **EntradasYa** en Amazon EKS, conectándolos con la configuración compartida del clúster y exponiéndolos internamente para los servicios `web` y `orders`.

---

## 1. Resumen de Servicios

| Microservicio | Archivo | Puerto | Ruta DNS Interna | Base de Datos |
| :--- | :--- | :---: | :--- | :--- |
| **auth** | `auth.yaml` | `3001` | `http://auth:3001` | `auth_db` |
| **events** | `events.yaml` | `3002` | `http://events:3002` | `events_db` |
| **payments** | `payments.yaml` | `3003` | `http://payments:3003` | `payments_db` |
| **checkin** | `checkin.yaml` | `3007` | `http://checkin:3007` | `checkin_db` |

---

## 2. Dependencias e Integración

* **Parte 6 (Infraestructura):** Permisos RBAC dentro del namespace `entradasya` en Amazon EKS.
* **Parte 4 (Configuración y BD):** Consumen variables de red desde el ConfigMap `entradasya-config`, credenciales desde el Secret `entradasya-secrets` y se conectan al servicio interno `postgres:5432`.
* **Parte 3 (Imágenes):** Utilizan las imágenes publicadas en GitHub Container Registry (`ghcr.io/romeromonterocg-lab/entradasya-*`).
* **Entrega a `web` y `orders`:** Expone los 4 `Service` de tipo `ClusterIP` para comunicación interna segura.

---

## 3. Explicación de los Manifiestos (`Deployment` y `Service`)

Cada archivo `.yaml` contiene dos recursos:

* **Deployment:** Descarga la imagen Docker correspondiente, mantiene `1` réplica activa e inyecta las variables de entorno desde `entradasya-config` y `entradasya-secrets`. Incluye límites de CPU/memoria y sondas de salud (`livenessProbe` por TCP y `readinessProbe` por HTTP en `/health`).
* **Service (`ClusterIP`):** Asigna una IP interna fija y un nombre DNS dentro del clúster para redirigir el tráfico hacia los Pods saludables de cada microservicio.

---

## 4. Despliegue y Verificación en Kubernetes

**Aplicar los 4 manifiestos:**
```powershell
kubectl apply -f auth.yaml -f events.yaml -f payments.yaml -f checkin.yaml
```

**Verificar el estado de los recursos (`kubectl get all`):**
```powershell
kubectl get all -n entradasya -l 'app in (auth,events,payments,checkin)'
```

> **Nota sobre el estado `Pending`:** Los `Services` y `Deployments` ya están configurados en EKS. Mientras el administrador del clúster mantenga el *Node Group* EC2 escalado a `0` por ahorro de costos, los Pods permanecerán en `Pending` y pasarán automáticamente a `Running` al encender los nodos.

---

## 5. Prueba de Salud (`/health`)

* **En EKS (con nodos activos):** Redirigir cada servicio mediante `kubectl port-forward svc/<servicio> <puerto>:<puerto> -n entradasya` y consultar `http://localhost:<puerto>/health`.
* **En entorno local (respaldo sin nodos activos):** Ejecutar el script `prueba-health.ps1` para levantar y validar los endpoints `/health` en los puertos `3001`, `3002`, `3003` y `3007` desde el navegador o PowerShell, verificando respuesta HTTP `200 OK` (`{"status":"ok"}`).
