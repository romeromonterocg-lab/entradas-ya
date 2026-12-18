// Prueba de punta a punta contra el clúster. Requiere Node 18+ y kubectl conectado.
// Uso: node k8s/02-servicios-b-web/prueba-e2e.mjs [http://dns-del-balanceador]
import { execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';

const kubectl = (...a) => execFileSync('kubectl', ['-n', 'entradasya', ...a], { encoding: 'utf8' });
const base = (process.argv[2] ??
  `http://${kubectl('get', 'service', 'web', '-o', 'jsonpath={.status.loadBalancer.ingress[0].hostname}')}`)
  .replace(/\/$/, '');
const marca = Date.now();
const clave = randomBytes(9).toString('base64url'); // distinta en cada ejecución

async function api(ruta, { token, body, metodo, espera = [200, 201] } = {}) {
  const r = await fetch(`${base}/api/${ruta}`, {
    method: metodo ?? (body ? 'POST' : 'GET'),
    headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
    body: body && JSON.stringify(body),
  });
  const texto = await r.text();
  if (!espera.includes(r.status)) throw new Error(`${ruta} -> ${r.status} ${texto}`);
  return r.headers.get('content-type')?.includes('json') ? JSON.parse(texto) : texto;
}
function comprobar(ok, nombre) {
  if (!ok) throw new Error(`FALLA: ${nombre}`);
  console.log(`OK  ${nombre}`);
}
const login = async (correo) => (await api('auth/login', { body: { correo, password: clave } })).token;

// organizador y portero solo se crean desde dentro del pod de auth
for (const rol of ['organizador', 'portero']) {
  kubectl('exec', 'deploy/auth', '--', '/nodejs/bin/node', 'src/crear-usuario.js',
    `Prueba ${rol}`, `${rol}.${marca}@test.com`, clave, rol);
}
const organizador = await login(`organizador.${marca}@test.com`);
const portero = await login(`portero.${marca}@test.com`);
await api('auth/register', { body: { nombre: 'Cliente Prueba', correo: `cliente.${marca}@test.com`, password: clave } });
const cliente = await login(`cliente.${marca}@test.com`);
comprobar(organizador && portero && cliente, 'usuarios creados e ingreso correcto');

const evento = await api('events/eventos', { token: organizador, body: {
  nombre: `Concierto de prueba ${marca}`, fecha: new Date(Date.now() + 30 * 864e5).toISOString(),
  lugar: 'Auditorio', sectores: [{ nombre: 'General', precio: 50, cupo: 100 }] } });
await api(`events/eventos/${evento.id}/publicar`, { token: organizador, metodo: 'POST' });
comprobar(true, 'evento publicado');

const sector_id = evento.sectores[0].id;
await api('orders/ordenes', { token: cliente, espera: [402],
  body: { sector_id, cantidad: 1, tarjeta: '4111111111110000' } });
comprobar(true, 'tarjeta terminada en 0000 rechazada');

const orden = await api('orders/ordenes', { token: cliente,
  body: { sector_id, cantidad: 2, tarjeta: '4111111111111111' } });
comprobar(orden.estado === 'pagada' && orden.entradas.length === 2, 'compra pagada con 2 entradas');
comprobar(orden.correo_enviado === true, 'correo de confirmación enviado');

const codigo = orden.entradas[0];
const pdf = await api(`tickets/entradas/${codigo}/pdf`, { token: cliente });
comprobar(pdf.startsWith('%PDF'), 'PDF descargado');

const ingreso = () => api('checkin/ingresos', { token: portero, body: { codigo, evento_id: evento.id } });
comprobar((await ingreso()).permitido === true, 'portero permite el ingreso');
comprobar((await ingreso()).permitido === false, 'segundo ingreso rechazado');
console.log(`\nTodo correcto en ${base}`);
