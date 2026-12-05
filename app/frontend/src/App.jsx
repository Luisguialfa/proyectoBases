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
import RutaProtegida from './components/RutaProtegida';

const cliente = (pagina) => <RutaProtegida rol={2}>{pagina}</RutaProtegida>;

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
      <Route path="/admin" element={<RutaProtegida rol={1}><Inicio /></RutaProtegida>} />
    </Routes>
  );
}