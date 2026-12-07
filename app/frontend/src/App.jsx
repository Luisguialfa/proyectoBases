import { Routes, Route } from 'react-router-dom';
import Login from './pages/Login';
import Registro from './pages/Registro';
import Inicio from './pages/Inicio';
import Catalogo from './pages/Catalogo';
import Detalle from './pages/Detalle';
import Perfil from './pages/Perfil';
import Carrito from './pages/Carrito';
import Checkout from './pages/Checkout';
import MisPedidos from './pages/MisPedidos';
import PedidoDetalle from './pages/PedidoDetalle';
import AdminPedidos from './pages/AdminPedidos';
import AdminInventario from './pages/AdminInventario';
import AdminProductos from './pages/AdminProductos';
import AdminCatalogoSimple from './pages/AdminCatalogoSimple';
import AdminClientes from './pages/AdminClientes';
import AdminPromociones from './pages/AdminPromociones';
import AdminReportes from './pages/AdminReportes';
import RutaProtegida from './components/RutaProtegida';

const cliente = (pagina) => <RutaProtegida rol={2}>{pagina}</RutaProtegida>;
const admin = (pagina) => <RutaProtegida rol={1}>{pagina}</RutaProtegida>;

export default function App() {
  return (
    <Routes>
      <Route path="/login" element={<Login />} />
      <Route path="/registro" element={<Registro />} />
      <Route path="/" element={<Catalogo />} />
      <Route path="/producto/:id" element={<Detalle />} />

      <Route path="/perfil" element={cliente(<Perfil />)} />
      <Route path="/carrito" element={cliente(<Carrito />)} />
      <Route path="/checkout" element={cliente(<Checkout />)} />
      <Route path="/pedidos" element={cliente(<MisPedidos />)} />
      <Route path="/pedidos/:id" element={cliente(<PedidoDetalle />)} />

      <Route path="/admin" element={admin(<Inicio />)} />
      <Route path="/admin/pedidos" element={admin(<AdminPedidos />)} />
      <Route path="/admin/pedidos/:id" element={admin(<PedidoDetalle admin />)} />
      <Route path="/admin/inventario" element={admin(<AdminInventario />)} />
      <Route path="/admin/productos" element={admin(<AdminProductos />)} />
      <Route path="/admin/marcas" element={admin(<AdminCatalogoSimple key="marcas" tipo="marcas" titulo="Marcas" singular="Marca" />)} />
      <Route path="/admin/categorias" element={admin(<AdminCatalogoSimple key="categorias" tipo="categorias" titulo="Categorías" singular="Categoría" />)} />
      <Route path="/admin/clientes" element={admin(<AdminClientes />)} />
      <Route path="/admin/promociones" element={admin(<AdminPromociones />)} />
      <Route path="/admin/reportes" element={admin(<AdminReportes />)} />
    </Routes>
  );
}