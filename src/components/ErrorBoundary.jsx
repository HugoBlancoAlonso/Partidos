import { Component } from 'react';

// Si una pantalla falla, muestra un mensaje en vez de dejar la app en blanco.
export default class ErrorBoundary extends Component {
  state = { hasError: false };

  static getDerivedStateFromError() {
    return { hasError: true };
  }

  componentDidCatch(error, info) {
    console.error('Error inesperado en la app:', error, info.componentStack);
  }

  render() {
    if (!this.state.hasError) return this.props.children;

    return (
      <div className="app-loading">
        <div className="app-error" role="alert">
          <h1 className="app-error__title">Algo ha fallado</h1>
          <p className="app-error__text">
            No se ha podido mostrar esta pantalla. Tus partidos vistos siguen guardados.
          </p>
          <button className="app-error__btn" onClick={() => window.location.reload()}>
            Recargar
          </button>
          <a className="app-error__link" href="/">Volver al inicio</a>
        </div>
      </div>
    );
  }
}
